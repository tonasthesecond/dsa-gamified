package compileservice;

import java.io.File;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.DirectoryStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HexFormat;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.LinkedHashSet;
import java.util.Set;
import java.util.concurrent.Semaphore;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import org.teavm.diagnostics.DefaultProblemTextConsumer;
import org.teavm.model.TextLocation;
import org.teavm.tooling.TeaVMTool;
import org.teavm.vm.TeaVMPhase;
import org.teavm.vm.TeaVMProgressFeedback;
import org.teavm.vm.TeaVMProgressListener;

/**
 * Turns a Submission.java into classes.js: javac in a child process (its own
 * heap, killed at the deadline, blind to the server's classpath), then TeaVM
 * in-process (cancelled through its progress listener). At most {@link #SLOTS}
 * compile at once and a request waits {@link #WAIT_MS} for one; a source
 * compiled before comes from the cache. See ARCHITECTURE.md 4.1.
 */
final class Compiler {
    static final int SLOTS = 2;
    /** How long a /build waits for a slot before answering busy; with TIMEOUT_MS it stays under the client's 30 s. */
    static final long WAIT_MS = 8_000;
    static final long TIMEOUT_MS = 20_000;
    /** TIMEOUT_MS, or lower for a test (DSA_COMPILE_TIMEOUT_MS); never higher. */
    private final long timeoutMs;
    static final int CACHE_ENTRIES = 64;
    private static final int JAVAC_HEAP_MB = 256;
    private static final int MAX_PROBLEM_CHARS = 20_000;

    /** What /build gets: a work dir holding out/classes.js, or the problems to show, or busy. */
    static final class Result {
        final Path workDir;
        final String problems;
        final boolean busy;
        final boolean cached;

        private Result(Path workDir, String problems, boolean busy, boolean cached) {
            this.workDir = workDir;
            this.problems = problems;
            this.busy = busy;
            this.cached = cached;
        }
    }

    /** A finished compile: classes.js, or the problems javac or TeaVM reported. */
    private static final class Cached {
        final byte[] classesJs;
        final String problems;

        Cached(byte[] classesJs, String problems) {
            this.classesJs = classesJs;
            this.problems = problems;
        }
    }

    private final Path javac = Path.of(System.getProperty("java.home"), "bin", "javac");
    private final Semaphore slots = new Semaphore(SLOTS, true);
    private final AtomicInteger waiting = new AtomicInteger();
    private final Map<String, Cached> cache = new LinkedHashMap<>(16, 0.75f, true) {
        @Override
        protected boolean removeEldestEntry(Map.Entry<String, Cached> eldest) {
            return size() > CACHE_ENTRIES;
        }
    };

    Compiler(long timeoutMs) throws IOException {
        this.timeoutMs = Math.min(timeoutMs, TIMEOUT_MS);
        if (!Files.isExecutable(javac)) {
            throw new IOException("no javac at " + javac + "; the service needs a JDK, not a JRE");
        }
    }

    /** Compiles in progress now. */
    int compiling() {
        return SLOTS - slots.availablePermits();
    }

    /** Requests waiting for a slot now. */
    int waiting() {
        return waiting.get();
    }

    /** Compiles source (already checked for size and a package line). */
    Result compile(String source) throws Exception {
        String key = sha256(source);
        Result hit = fromCache(key);
        if (hit != null) {
            return hit;
        }
        waiting.incrementAndGet();
        boolean got;
        try {
            got = slots.tryAcquire(WAIT_MS, TimeUnit.MILLISECONDS);
        } finally {
            waiting.decrementAndGet();
        }
        if (!got) {
            return new Result(null, null, true, false);
        }
        try {
            // Another request may have compiled the same source while this one waited.
            hit = fromCache(key);
            return hit != null ? hit : compileNow(key, source);
        } finally {
            slots.release();
        }
    }

    private Result compileNow(String key, String source) throws Exception {
        long deadline = System.currentTimeMillis() + timeoutMs;
        Path workDir = Files.createTempDirectory("dsagame-build");
        boolean kept = false;
        try {
            Files.writeString(workDir.resolve("Submission.java"), source);
            copySources(Path.of("api"), workDir);
            copySources(Path.of("runner"), workDir);
            String problems = javac(workDir, deadline);
            if (problems == null) {
                problems = teavm(workDir, deadline);
            }
            if (problems == TIMED_OUT) {
                // Not cached: a slow compile may be the machine's load, not the source.
                return new Result(null, "Compiling took longer than " + (timeoutMs >= 1000 ? timeoutMs / 1000 + " s" : timeoutMs + " ms")
                        + ", so it was stopped. Look for very deep nesting or huge expressions.", false, false);
            }
            Path classesJs = workDir.resolve("out").resolve("classes.js");
            remember(key, new Cached(problems == null ? Files.readAllBytes(classesJs) : null, problems));
            if (problems != null) {
                return new Result(null, problems, false, false);
            }
            kept = true;
            return new Result(workDir, null, false, false);
        } finally {
            if (!kept) {
                Server.deleteTree(workDir);
            }
        }
    }

    // --- Cache ---

    private Result fromCache(String key) throws IOException {
        Cached cached;
        synchronized (cache) {
            cached = cache.get(key);
        }
        if (cached == null) {
            return null;
        }
        if (cached.problems != null) {
            return new Result(null, cached.problems, false, true);
        }
        Path workDir = Files.createTempDirectory("dsagame-build");
        Files.createDirectories(workDir.resolve("out"));
        Files.write(workDir.resolve("out").resolve("classes.js"), cached.classesJs);
        return new Result(workDir, null, false, true);
    }

    private void remember(String key, Cached cached) {
        synchronized (cache) {
            cache.put(key, cached);
        }
    }

    private static String sha256(String source) {
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            return HexFormat.of().formatHex(digest.digest(source.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }

    // --- Steps ---

    /** Marks a step that ran out of time; compared by identity. */
    private static final String TIMED_OUT = new String("timed out");

    /**
     * Returns javac's output on failure, TIMED_OUT, or null if everything compiled.
     * Only the build's own sources are on the classpath: the server's has
     * teavm-jso, which would let student code run raw JS in node.
     */
    private String javac(Path workDir, long deadline) throws IOException, InterruptedException {
        List<String> cmd = new ArrayList<>(List.of(javac.toString(), "-J-Xmx" + JAVAC_HEAP_MB + "m",
                "-J-XX:TieredStopAtLevel=1", "-encoding", "UTF-8", "-classpath", workDir.toString(),
                "-proc:none", "-d", workDir.toString()));
        for (Path source : javaSources(workDir)) {
            cmd.add(source.toString());
        }
        Path log = workDir.resolve("javac.log");
        Process process = new ProcessBuilder(cmd).redirectErrorStream(true)
                .redirectOutput(log.toFile()).start();
        long left = deadline - System.currentTimeMillis();
        if (!process.waitFor(Math.max(left, 1), TimeUnit.MILLISECONDS)) {
            process.destroyForcibly();
            process.waitFor();
            return TIMED_OUT;
        }
        String output = readCapped(log);
        Files.deleteIfExists(log);
        if (process.exitValue() == 0) {
            return null;
        }
        // Strip the temp dir so students see "Submission.java:5: error: ...".
        return output.replace(workDir + File.separator, "").replace(workDir.toString(), "");
    }

    /** Returns TeaVM's problems on failure, TIMED_OUT, or null if the build was clean. */
    private static String teavm(Path workDir, long deadline) throws Exception {
        TeaVMTool tool = new TeaVMTool();
        tool.setMainClass("Runner");
        tool.setTargetType(org.teavm.tooling.TeaVMTargetType.JAVASCRIPT);
        tool.setTargetFileName("classes.js");
        tool.setClassLoader(new java.net.URLClassLoader(new java.net.URL[]{workDir.toUri().toURL()}));
        tool.setTargetDirectory(workDir.resolve("out").toFile());
        tool.setProgressListener(new TeaVMProgressListener() {
            @Override
            public TeaVMProgressFeedback phaseStarted(TeaVMPhase phase, int count) {
                return feedback();
            }

            @Override
            public TeaVMProgressFeedback progressReached(int progress) {
                return feedback();
            }

            private TeaVMProgressFeedback feedback() {
                return System.currentTimeMillis() > deadline ? TeaVMProgressFeedback.CANCEL
                        : TeaVMProgressFeedback.CONTINUE;
            }
        });
        tool.generate();
        if (tool.wasCancelled()) {
            return TIMED_OUT;
        }

        // One line per distinct problem, with its line in Submission.java when TeaVM knows it.
        DefaultProblemTextConsumer consumer = new DefaultProblemTextConsumer();
        Set<String> problems = new LinkedHashSet<>();
        for (var problem : tool.getProblemProvider().getProblems()) {
            consumer.clear();
            problem.render(consumer);
            TextLocation where = problem.getLocation() == null ? null : problem.getLocation().getSourceLocation();
            String at = where != null && !where.isEmpty() && "Submission.java".equals(where.getFileName())
                    ? "Submission.java:" + where.getLine() + ": " : "";
            problems.add(at + consumer.getText());
        }
        if (problems.isEmpty()) {
            return null;
        }
        return "TeaVM build problems (this Java is not available in the game):\n" + String.join("\n", problems);
    }

    private static String readCapped(Path file) throws IOException {
        String text = Files.readString(file, StandardCharsets.UTF_8);
        return text.length() <= MAX_PROBLEM_CHARS ? text
                : text.substring(0, MAX_PROBLEM_CHARS) + "\n... (cut short)";
    }

    /** Copies every .java file under root into workDir, keeping its package directories. */
    private static void copySources(Path root, Path workDir) throws IOException {
        for (Path source : javaSources(root)) {
            Path target = workDir.resolve(root.relativize(source).toString());
            Files.createDirectories(target.getParent());
            Files.copy(source, target, StandardCopyOption.REPLACE_EXISTING);
        }
    }

    private static List<Path> javaSources(Path root) throws IOException {
        List<Path> sources = new ArrayList<>();
        try (DirectoryStream<Path> entries = Files.newDirectoryStream(root)) {
            for (Path entry : entries) {
                if (Files.isDirectory(entry)) {
                    sources.addAll(javaSources(entry));
                } else if (entry.getFileName().toString().endsWith(".java")) {
                    sources.add(entry);
                }
            }
        }
        Collections.sort(sources);
        return sources;
    }
}

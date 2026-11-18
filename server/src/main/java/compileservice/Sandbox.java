package compileservice;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.stream.Stream;

/**
 * How a node instance is started. With bwrap (the default) it gets no network,
 * a read-only filesystem holding only /usr, host.js and its own classes.js,
 * and a fresh tmpfs /tmp. With a delegated cgroup (DSA_CGROUP=delegate, set by
 * the systemd unit with Delegate=yes) each instance also gets its own cgroup
 * capping its memory and process count. See ARCHITECTURE.md 4.2.
 */
final class Sandbox {
    static final long MEMORY_MAX_BYTES = 320L * 1024 * 1024;
    static final int PIDS_MAX = 16;
    private static final Path CGROUP_FS = Path.of("/sys/fs/cgroup");
    /** Where host.js and classes.js appear inside the sandbox. */
    private static final String INSIDE = "/runner";

    private final boolean bwrap;
    /** Our delegated cgroup, whose children are the instances' cgroups; null without one. */
    private final Path cgroupRoot;
    private final Path node;

    private Sandbox(boolean bwrap, Path cgroupRoot, Path node) {
        this.bwrap = bwrap;
        this.cgroupRoot = cgroupRoot;
        this.node = node;
    }

    /**
     * Reads DSA_SANDBOX ("bwrap", the default, or "off" for a machine without
     * bwrap) and DSA_CGROUP ("delegate", or unset for no per-instance cgroup).
     * Throws if what was asked for cannot be had, so the service never runs
     * looser than configured.
     */
    static Sandbox fromEnvironment() throws IOException {
        String mode = System.getenv().getOrDefault("DSA_SANDBOX", "bwrap");
        if (!mode.equals("bwrap") && !mode.equals("off")) {
            throw new IOException("DSA_SANDBOX must be bwrap or off, not " + mode);
        }
        Path node = findNode();
        boolean bwrap = mode.equals("bwrap");
        List<String> probe = new ArrayList<>(baseArgs(node));
        probe.addAll(List.of("--remount-ro", "/", "--", node.toString(), "-e", "0"));
        String failure = bwrap ? failure(probe.toArray(new String[0])) : null;
        if (failure != null) {
            throw new IOException("bwrap --unshare-all does not work here (" + failure + "); install"
                    + " bubblewrap, allow unprivileged user namespaces, or set DSA_SANDBOX=off on a"
                    + " development machine");
        }
        Path cgroupRoot = null;
        String cgroup = System.getenv().getOrDefault("DSA_CGROUP", "");
        if (cgroup.equals("delegate")) {
            cgroupRoot = delegate();
        } else if (!cgroup.isEmpty()) {
            throw new IOException("DSA_CGROUP must be delegate or unset, not " + cgroup);
        }
        return new Sandbox(bwrap, cgroupRoot, node);
    }

    /** One line for the log at startup. */
    String describe() {
        return "sandbox: " + (bwrap ? "bwrap" : "OFF (DSA_SANDBOX=off)") + ", per-instance cgroup: "
                + (cgroupRoot != null ? cgroupRoot + " (memory " + MEMORY_MAX_BYTES / (1024 * 1024)
                + " MB, " + PIDS_MAX + " pids)" : "none");
    }

    /** The command that runs host.js on classes.js, inside the sandbox and the instance's cgroup. */
    List<String> command(String instanceId, Path hostJs, Path classesJs) throws IOException {
        List<String> cmd = new ArrayList<>();
        Path cgroup = cgroupRoot == null ? null : createCgroup(instanceId);
        if (cgroup != null) {
            // The shell joins the cgroup before exec, so node and anything it forks start inside it.
            cmd.addAll(List.of("/bin/sh", "-c", "echo $$ > \"$0\" && exec \"$@\"",
                    cgroup.resolve("cgroup.procs").toString()));
        }
        String nodeHeap = "--max-old-space-size=" + Server.NODE_HEAP_MB;
        if (!bwrap) {
            cmd.addAll(List.of(node.toString(), nodeHeap, hostJs.toString(), classesJs.toString()));
            return cmd;
        }
        cmd.addAll(baseArgs(node));
        cmd.addAll(List.of("--ro-bind", hostJs.toString(), INSIDE + "/host.js",
                "--ro-bind", classesJs.toString(), INSIDE + "/classes.js",
                "--remount-ro", "/", "--chdir", "/tmp", "--",
                node.toString(), nodeHeap, INSIDE + "/host.js", INSIDE + "/classes.js"));
        return cmd;
    }

    /** bwrap and the mounts every instance shares: /usr, the top-level links into it, node, /proc, /dev, /tmp. */
    private static List<String> baseArgs(Path node) throws IOException {
        List<String> args = new ArrayList<>(List.of("bwrap", "--unshare-all", "--die-with-parent",
                "--new-session", "--clearenv", "--ro-bind", "/usr", "/usr"));
        for (String dir : List.of("bin", "sbin", "lib", "lib64")) {
            Path top = Path.of("/", dir);
            if (Files.isSymbolicLink(top)) {
                args.addAll(List.of("--symlink", Files.readSymbolicLink(top).toString(), top.toString()));
            } else if (Files.isDirectory(top)) {
                args.addAll(List.of("--ro-bind", top.toString(), top.toString()));
            }
        }
        if (!node.startsWith("/usr")) {
            // A node outside /usr (nvm, a tarball) brings its whole install directory.
            Path install = node.getParent().getParent();
            args.addAll(List.of("--ro-bind", install.toString(), install.toString()));
        }
        args.addAll(List.of("--proc", "/proc", "--dev", "/dev", "--tmpfs", "/tmp"));
        return args;
    }

    /** Kills whatever is left in the instance's cgroup and removes it; quiet if there is none. */
    void release(String instanceId) {
        if (cgroupRoot == null) {
            return;
        }
        Path cgroup = cgroupRoot.resolve(instanceId);
        try {
            if (Files.isDirectory(cgroup)) {
                Files.writeString(cgroup.resolve("cgroup.kill"), "1");
            }
        } catch (IOException ignored) {
            // Already gone.
        }
        removeWhenEmpty(cgroup);
    }

    /** Removes instance cgroups whose processes have all exited; the janitor calls it. */
    void sweep() {
        if (cgroupRoot == null) {
            return;
        }
        try (Stream<Path> children = Files.list(cgroupRoot)) {
            children.filter(p -> p.getFileName().toString().startsWith("i")).forEach(Sandbox::removeWhenEmpty);
        } catch (IOException ignored) {
            // Try again next sweep.
        }
    }

    private Path createCgroup(String instanceId) throws IOException {
        Path cgroup = cgroupRoot.resolve(instanceId);
        Files.createDirectory(cgroup);
        Files.writeString(cgroup.resolve("memory.max"), Long.toString(MEMORY_MAX_BYTES));
        Files.writeString(cgroup.resolve("memory.swap.max"), "0");
        Files.writeString(cgroup.resolve("pids.max"), Integer.toString(PIDS_MAX));
        return cgroup;
    }

    private static void removeWhenEmpty(Path cgroup) {
        try {
            if (Files.isDirectory(cgroup) && Files.readString(cgroup.resolve("cgroup.procs")).isBlank()) {
                Files.delete(cgroup);  // rmdir; a cgroup's files are not real files
            }
        } catch (IOException ignored) {
            // Still has a process, or already gone: the next sweep tries again.
        }
    }

    /**
     * Makes our own cgroup a parent of instance cgroups. cgroup v2 lets only a
     * cgroup with no processes of its own hand controllers to children, so every
     * process in it (this JVM, and a launcher if any) moves to a "service" child.
     */
    private static Path delegate() throws IOException {
        String own = null;
        for (String line : Files.readAllLines(Path.of("/proc/self/cgroup"))) {
            if (line.startsWith("0::")) {
                own = line.substring(3);
            }
        }
        if (own == null) {
            throw new IOException("DSA_CGROUP=delegate needs cgroup v2");
        }
        Path root = CGROUP_FS.resolve(own.substring(1));
        Path service = root.resolve("service");
        try {
            if (!Files.isDirectory(service)) {
                Files.createDirectory(service);
            }
            for (String pid : Files.readString(root.resolve("cgroup.procs")).split("\n")) {
                if (!pid.isBlank()) {
                    Files.writeString(service.resolve("cgroup.procs"), pid.trim());
                }
            }
            Files.writeString(root.resolve("cgroup.subtree_control"), "+memory +pids");
        } catch (IOException e) {
            throw new IOException("DSA_CGROUP=delegate, but " + root + " is not delegated to this user"
                    + " (systemd: Delegate=yes): " + e.getMessage(), e);
        }
        return root;
    }

    private static Path findNode() throws IOException {
        for (String dir : System.getenv().getOrDefault("PATH", "/usr/bin").split(":")) {
            Path candidate = Path.of(dir, "node");
            if (Files.isExecutable(candidate)) {
                return candidate.toRealPath();
            }
        }
        throw new IOException("node is not on the PATH");
    }

    /** Null if the command exits 0, else what went wrong (its output, cut short). */
    private static String failure(String... command) {
        try {
            Process p = new ProcessBuilder(command).redirectErrorStream(true).start();
            String output = new String(p.getInputStream().readNBytes(2_000), java.nio.charset.StandardCharsets.UTF_8).trim();
            return p.waitFor() == 0 ? null : output.isEmpty() ? "exit " + p.exitValue() : output;
        } catch (IOException e) {
            return e.getMessage();
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            return "interrupted";
        }
    }
}

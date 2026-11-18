package compileservice;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import com.sun.net.httpserver.*;

/**
 * Runs student code for the Godot client and knows nothing about the game:
 * /build compiles a Submission, /start makes a fresh one, /party hands it the
 * scouting report and returns who it picks, /decide hands it a state and
 * returns its command, /close throws the build away, /health says how busy it
 * is. See ../docs/runner.md.
 */
public class Server {
    private static final int MAX_BODY_BYTES = 50_000;
    static final int NODE_HEAP_MB = 256;
    /** Per /decide or /start call. The client picks its own with timeout_ms, up to the max. */
    private static final long DEFAULT_CALL_TIMEOUT_MS = 1_000;
    private static final long MAX_CALL_TIMEOUT_MS = 10_000;
    private static final int MAX_STATE_BYTES = 1_000_000;
    private static final Pattern TIMEOUT_MS = Pattern.compile("[0-9]{1,6}");
    /** Running battles at once (ARCHITECTURE.md 4.3: 8 fit 2.5 GB at 320 MB each); DSA_MAX_INSTANCES overrides. */
    private static final int DEFAULT_MAX_INSTANCES = 8;
    private static Builds BUILDS;
    private static Compiler COMPILER;
    /** A response's status and, for a student's mistake, its error kind: for the request log. */
    private static final Pattern STATUS = Pattern.compile("^\\{\"status\":\"([a-z_]+)\"");
    private static final Pattern ERROR_KIND = Pattern.compile("\"error\":\\{\"kind\":\"([a-z_]+)\"");
    private static final Pattern PACKAGE_LINE = Pattern.compile("(?m)^\\s*package\\s");

    public static void main(String[] args) throws IOException {
        int port = intFromEnvironment("PORT", 8080);
        int maxInstances = intFromEnvironment("DSA_MAX_INSTANCES", DEFAULT_MAX_INSTANCES);
        Sandbox sandbox = Sandbox.fromEnvironment();
        BUILDS = new Builds(sandbox, maxInstances);
        COMPILER = new Compiler(intFromEnvironment("DSA_COMPILE_TIMEOUT_MS", (int) Compiler.TIMEOUT_MS));
        // BIND=127.0.0.1 behind Caddy, so only the proxy (and its rate limits) can reach it.
        String bind = System.getenv().getOrDefault("BIND", "0.0.0.0");
        HttpServer server = HttpServer.create(new InetSocketAddress(bind, port), 0);
        server.createContext("/build", exchange -> respond(exchange, Server::handleBuild));
        server.createContext("/start", exchange -> respond(exchange, Server::handleStart));
        server.createContext("/party", exchange -> respond(exchange, ex -> handleCall(ex, "party")));
        server.createContext("/decide", exchange -> respond(exchange, ex -> handleCall(ex, "decide")));
        server.createContext("/close", exchange -> respond(exchange, Server::handleClose));
        server.createContext("/health", exchange -> respond(exchange, Server::handleHealth));
        // The default executor is one thread, which would make every battle wait
        // on whichever /decide is sitting out its timeout.
        server.setExecutor(java.util.concurrent.Executors.newCachedThreadPool());
        server.start();
        System.out.println(sandbox.describe() + ", at most " + maxInstances + " running battles");
        System.out.println("Listening on " + bind + ":" + port);
    }

    private static int intFromEnvironment(String name, int fallback) {
        String value = System.getenv(name);
        if (value == null || value.isBlank()) {
            return fallback;
        }
        int parsed = Integer.parseInt(value.trim());
        if (parsed < 1) {
            throw new IllegalArgumentException(name + " must be at least 1");
        }
        return parsed;
    }

    private interface Handler {
        String handle(HttpExchange exchange) throws Exception;
    }

    /** Always 200, always JSON, always a status; logs one line per request, never the source. */
    private static void respond(HttpExchange exchange, Handler handler) throws IOException {
        long started = System.nanoTime();
        String body;
        try {
            body = handler.handle(exchange);
        } catch (Throwable t) {
            body = reply("runtime_error", "Server error: " + t);
        }
        byte[] resp = body.getBytes(StandardCharsets.UTF_8);
        exchange.getResponseHeaders().add("Access-Control-Allow-Origin", "*");
        exchange.getResponseHeaders().add("Content-Type", "application/json");
        exchange.sendResponseHeaders(200, resp.length);
        exchange.getResponseBody().write(resp);
        exchange.close();
        log(exchange.getRequestURI().getPath(), body, (System.nanoTime() - started) / 1_000_000);
    }

    /** {"endpoint", "status", "ms", "kind"?}: what the journal keeps of a request. */
    private static void log(String endpoint, String body, long ms) {
        Matcher status = STATUS.matcher(body);
        Matcher kind = ERROR_KIND.matcher(body);
        System.out.println("{\"endpoint\":" + quote(endpoint) + ",\"status\":"
                + quote(status.find() ? status.group(1) : "?") + ",\"ms\":" + ms
                + (kind.find() ? ",\"kind\":" + quote(kind.group(1)) : "") + "}");
    }

    /** POST /build, body Submission.java: compiles it and keeps it for /start. */
    private static String handleBuild(HttpExchange exchange) throws Exception {
        byte[] raw = exchange.getRequestBody().readNBytes(MAX_BODY_BYTES + 1);
        if (raw.length > MAX_BODY_BYTES) {
            return reply("bad_request", "Submission is larger than " + MAX_BODY_BYTES + " bytes",
                    "\"build\":null");
        }
        String source = new String(raw, StandardCharsets.UTF_8);
        if (PACKAGE_LINE.matcher(source).find()) {
            return reply("compile_error",
                    "Remove the package line: Submission must be in the default package.",
                    "\"build\":null");
        }
        Compiler.Result compiled = COMPILER.compile(source);
        if (compiled.busy) {
            return reply("busy", "Every compile slot is in use; try again in a few seconds.", "\"build\":null");
        }
        if (compiled.problems != null) {
            return reply("compile_error", compiled.problems, "\"build\":null");
        }
        return reply("ok", "", "\"build\":" + quote(BUILDS.add(compiled.workDir)));
    }

    /** GET /health: whether the service is up, and how busy it is. */
    private static String handleHealth(HttpExchange exchange) {
        return reply("ok", "", "\"builds\":" + BUILDS.size(), "\"instances\":" + BUILDS.running(),
                "\"max_instances\":" + BUILDS.maxInstances(), "\"compiling\":" + COMPILER.compiling(),
                "\"waiting\":" + COMPILER.waiting());
    }

    /** POST /start?build=&amp;timeout_ms=: a fresh node process and a fresh Submission. */
    private static String handleStart(HttpExchange exchange) throws Exception {
        Map<String, String> query = parseQuery(exchange.getRequestURI().getRawQuery());
        String none = "\"instance\":null,\"console\":\"\",\"error\":null";
        Builds.Build build = BUILDS.get(query.get("build"));
        if (build == null) {
            return reply("unknown_build", "No build " + query.get("build")
                    + "; it was closed, expired or never existed.", none);
        }
        long timeout = DEFAULT_CALL_TIMEOUT_MS;
        String timeoutParam = query.get("timeout_ms");
        if (timeoutParam != null) {
            if (!TIMEOUT_MS.matcher(timeoutParam).matches()
                    || Long.parseLong(timeoutParam) < 1 || Long.parseLong(timeoutParam) > MAX_CALL_TIMEOUT_MS) {
                return reply("bad_request", "timeout_ms must be a whole number from 1 to "
                        + MAX_CALL_TIMEOUT_MS, none);
            }
            timeout = Long.parseLong(timeoutParam);
        }
        Instance instance = BUILDS.start(build, Path.of("runner", "host.js").toAbsolutePath(), timeout);
        if (instance == null) {
            return reply("busy", "Every battle slot is in use; try again in a few seconds.", none);
        }
        String line = instance.call("start");
        return spliceReply(line, "\"instance\":" + quote(instance.id) + ",", none);
    }

    /**
     * POST /decide?instance= (body the state JSON: the student's action for it) or
     * /party?instance= (body the scouting JSON: who the student picks).
     */
    private static String handleCall(HttpExchange exchange, String op) throws Exception {
        Map<String, String> query = parseQuery(exchange.getRequestURI().getRawQuery());
        String none = "\"console\":\"\",\"" + (op.equals("decide") ? "action" : "party") + "\":null,\"error\":null";
        String instanceId = query.get("instance");
        Builds.Build build = BUILDS.forInstance(instanceId);
        Instance instance = build == null ? null : build.instance(instanceId);
        if (instance == null || instance.isDead()) {
            return reply("unknown_instance", "No running battle " + instanceId
                    + "; it ended, was replaced by a later /start, or never existed.", none);
        }
        byte[] raw = exchange.getRequestBody().readNBytes(MAX_STATE_BYTES + 1);
        if (raw.length > MAX_STATE_BYTES) {
            return reply("bad_request", "The state is larger than " + MAX_STATE_BYTES + " bytes", none);
        }
        // One request per line to host.js. A raw line break can only be
        // whitespace between JSON tokens, never inside a string, so this keeps
        // the JSON the same.
        String state = new String(raw, StandardCharsets.UTF_8).replace('\r', ' ').replace('\n', ' ');
        return spliceReply(instance.call(op + "\t" + state), "", none);
    }

    /** POST /close?build=: stops its battle and deletes it. */
    private static String handleClose(HttpExchange exchange) throws Exception {
        Map<String, String> query = parseQuery(exchange.getRequestURI().getRawQuery());
        if (!BUILDS.close(query.get("build"))) {
            return reply("unknown_build", "No build " + query.get("build") + ".");
        }
        return reply("ok", "");
    }

    /**
     * Turns one line from host.js into a response: the fields it already has,
     * after status and message. A line from Runner that starts with "internal"
     * means this request was wrong, not the student's code.
     *
     * @param extra fields to put before the line's own, each followed by a comma
     * @param none the fields the response has when there is no line to use
     */
    private static String spliceReply(String line, String extra, String none) {
        if (line == null) {
            return reply("unknown_instance", "That battle has already ended.", none);
        }
        String internal = "{\"internal\":";
        if (line.startsWith(internal)) {
            return "{\"status\":\"bad_request\",\"message\":" + line.substring(internal.length(), line.length() - 1)
                    + "," + none + "}";
        }
        return "{\"status\":\"ok\",\"message\":\"\"," + extra + line.substring(1);
    }

    /** fields is more JSON fields after status and message, without a leading comma, or none. */
    private static String reply(String status, String message, String... fields) {
        StringBuilder sb = new StringBuilder();
        sb.append("{\"status\":").append(quote(status));
        sb.append(",\"message\":").append(quote(message));
        for (String field : fields) {
            sb.append(',').append(field);
        }
        sb.append('}');
        return sb.toString();
    }

    private static Map<String, String> parseQuery(String rawQuery) {
        Map<String, String> params = new HashMap<>();
        if (rawQuery == null) {
            return params;
        }
        for (String pair : rawQuery.split("&")) {
            int eq = pair.indexOf('=');
            if (eq < 0) {
                continue;
            }
            params.put(URLDecoder.decode(pair.substring(0, eq), StandardCharsets.UTF_8),
                    URLDecoder.decode(pair.substring(eq + 1), StandardCharsets.UTF_8));
        }
        return params;
    }

    static String quote(String s) {
        StringBuilder sb = new StringBuilder();
        sb.append('"');
        if (s != null) {
            for (int i = 0; i < s.length(); i++) {
                char c = s.charAt(i);
                if (c == '"') {
                    sb.append("\\\"");
                } else if (c == '\\') {
                    sb.append("\\\\");
                } else if (c == '\n') {
                    sb.append("\\n");
                } else if (c == '\r') {
                    sb.append("\\r");
                } else if (c == '\t') {
                    sb.append("\\t");
                } else if (c < 0x20 || c == 0x7f) {
                    sb.append(String.format("\\u%04x", (int) c));
                } else {
                    sb.append(c);
                }
            }
        }
        sb.append('"');
        return sb.toString();
    }

    static void deleteTree(Path root) {
        try (var paths = Files.walk(root)) {
            for (Path path : paths.sorted(Comparator.reverseOrder()).toList()) {
                Files.deleteIfExists(path);
            }
        } catch (IOException e) {
            System.err.println("could not delete " + root + ": " + e);
        }
    }
}

import dsagame.api.Strategy;

/**
 * The TeaVM main class. It knows nothing about the game: it turns state JSON
 * into Maps, hands them to the student's decide (or party), and sends back what
 * it returns, written as JSON, without looking inside.
 *
 * <p>runner/host.js loads the compiled program once and calls main once per
 * request, so the static instance below lives as long as the node process,
 * which is one battle. Args: &lt;nonce&gt; start, &lt;nonce&gt; decide
 * &lt;state JSON&gt;, or &lt;nonce&gt; party &lt;scouting JSON&gt;.
 *
 * <p>The reply is printed as the nonce followed by one JSON object. The student
 * shares this stdout; the host picks the reply out by the nonce, which is fresh
 * for every call and never visible to student code, so no amount of printing
 * can fake a reply. A decide reply is {"action":...,"error":null} or
 * {"action":null,"error":{"kind":...,"message":...}}; a party reply the same
 * with "party" for "action"; a start reply has neither. When the request itself was wrong rather than the
 * student's code, the reply is {"internal":"..."}, and "internal" is always its
 * first key so the host and the server can tell it apart by prefix alone.
 */
public class Runner {
    private static Strategy instance;

    public static void main(String[] args) {
        String nonce = args[0];
        System.out.println(nonce + reply(args));
    }

    private static String reply(String[] args) {
        String op = args.length > 1 ? args[1] : "";
        if ("start".equals(op)) {
            instance = null;
            try {
                instance = new Submission();
            } catch (Throwable t) {
                return threw("constructor", t, null);
            }
            return "{\"error\":null}";
        }
        String field = "decide".equals(op) ? "action" : "party".equals(op) ? "party" : null;
        if (field == null || args.length < 3) {
            return internal("unknown request: " + op);
        }
        if (instance == null) {
            return internal(op + " before a successful start");
        }

        Object state;
        try {
            state = Json.parse(args[2]);
        } catch (IllegalArgumentException e) {
            return internal("the state is not JSON: " + e.getMessage());
        }
        if (!(state instanceof StrictMap)) {
            return internal("the state is not a JSON object");
        }

        Object returned;
        try {
            returned = "decide".equals(op) ? instance.decide((StrictMap) state) : instance.party((StrictMap) state);
        } catch (Throwable t) {
            return threw(op, t, field);
        }
        if (returned == null && "decide".equals(op)) {
            return error("returned_null", "decide() returned null", null, field);
        }
        String written;
        try {
            written = Json.write(returned);
        } catch (Throwable t) {
            // A Map holding something JSON can't carry, or holding itself.
            String message = t.getMessage();
            return error("bad_return", "what " + op + "() returned " + (message == null ? "is not JSON-like" : message),
                    null, field);
        }
        return "{\"" + field + "\":" + written + ",\"error\":null}";
    }

    /** field is the reply's result field ("action", "party"), or null for start. */
    private static String threw(String where, Throwable t, String field) {
        String message = t.getMessage();
        return error("threw", message == null ? "" : message,
                "\"exception\":" + Json.quote(t.getClass().getName())
                        + ",\"in\":" + Json.quote(where), field);
    }

    /**
     * extra is more fields for the error object, already JSON, or null. A start
     * reply has no result field; decide's is "action", party's "party".
     */
    private static String error(String kind, String message, String extra, String field) {
        StringBuilder sb = new StringBuilder();
        sb.append(field != null ? "{\"" + field + "\":null," : "{");
        sb.append("\"error\":{\"kind\":").append(Json.quote(kind));
        sb.append(",\"message\":").append(Json.quote(message));
        if (extra != null) {
            sb.append(',').append(extra);
        }
        sb.append("}}");
        return sb.toString();
    }

    private static String internal(String message) {
        return "{\"internal\":" + Json.quote(message) + "}";
    }
}

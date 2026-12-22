import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

public class Submission implements Strategy {
    public List<String> party(Map<String, Object> scouting) {
        return null;
    }

    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");
        Map<String, Object> target = enemies.get(0);
        Map<String, Object> body = (Map<String, Object>) target.get("body");
        return Command.use("attack").at((String) target.get("id")).crit(cycleStart(body));
    }

    // Walk from the head, remembering every node; the first repeat starts the loop.
    @SuppressWarnings("unchecked")
    static String cycleStart(Map<String, Object> body) {
        Map<String, Object> nodes = (Map<String, Object>) body.get("nodes");
        Set<String> seen = new HashSet<>();
        String cur = (String) body.get("head");
        while (cur != null) {
            if (!seen.add(cur)) return cur;
            cur = (String) ((Map<String, Object>) nodes.get(cur)).get("next");
        }
        return null;
    }
}

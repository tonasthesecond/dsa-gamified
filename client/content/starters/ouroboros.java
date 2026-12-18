import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

public class Submission implements Strategy {
    // Who fights: ids from scouting.get("roster"). null keeps the level's party.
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

    // Return the id of the node the list loops back to, or null if the list ends.
    @SuppressWarnings("unchecked")
    static String cycleStart(Map<String, Object> body) {
        Map<String, Object> nodes = (Map<String, Object>) body.get("nodes");
        String head = (String) body.get("head");
        // String next = (String) ((Map<String, Object>) nodes.get(head)).get("next");
        return null;
    }
}

import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

public class Submission implements Strategy {
    // Optional. Return the ids of who fights, taken from scouting.get("roster"). null keeps the level's own team.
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

    // EDIT HERE: write this method. Return the id of the first node you reach twice, or null if the list ends. Ids are Strings: cast `next` with (String).
    @SuppressWarnings("unchecked")
    static String cycleStart(Map<String, Object> body) {
        Map<String, Object> nodes = (Map<String, Object>) body.get("nodes");
        String head = (String) body.get("head");
        // String next = (String) ((Map<String, Object>) nodes.get(head)).get("next");
        // EDIT HERE: replace this return with the id of the loop's first node.
        return null;
    }
}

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
        return Command.use("attack").at((String) target.get("id")).crit(middle(body));
    }

    // EDIT HERE: write this method. Return the value of the middle link (the second of the two middle ones if the count is even).
    @SuppressWarnings("unchecked")
    static int middle(Map<String, Object> body) {
        Map<String, Object> nodes = (Map<String, Object>) body.get("nodes");
        String head = (String) body.get("head");
        // Map<String, Object> node = (Map<String, Object>) nodes.get(head); node.get("value"), node.get("next")
        // EDIT HERE: replace this return with the middle value.
        return 0;
    }
}

import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

public class Submission implements Strategy {
    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        Map<String, Object> self = (Map<String, Object>) state.get("self");
        Map<String, Object> rope = (Map<String, Object>) ((Map<String, Object>) self.get("kit")).get("rope");
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");

        Map<String, Object> strongest = enemies.get(0);
        for (Map<String, Object> enemy : enemies) {
            if (((Number) enemy.get("strength")).intValue() > ((Number) strongest.get("strength")).intValue()) {
                strongest = enemy;
            }
        }
        int k = ropeIndex(rope, (String) strongest.get("id"));
        if (k < 0) {
            return Command.use("tag").at((String) strongest.get("id"));
        }
        return Command.use("pull").args(k);
    }

    // EDIT HERE: write this method. Return how many knots from the head (0 = head) the knot tied to target is, or -1 if there is none.
    @SuppressWarnings("unchecked")
    int ropeIndex(Map<String, Object> rope, String target) {
        Map<String, Object> nodes = (Map<String, Object>) rope.get("nodes");
        String head = (String) rope.get("head");
        // Map<String, Object> knot = (Map<String, Object>) nodes.get(head); knot.get("target"), knot.get("next")
        // EDIT HERE: replace this return with the knot's position.
        return -1;
    }
}

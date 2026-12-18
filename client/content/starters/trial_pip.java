import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/** Trial: Pip. kit.rope = {"head": "r3", "nodes": {"r3": {"target": "e4", "next": "r1"}, ...}}. */
public class Submission implements Strategy {
    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        Map<String, Object> self = (Map<String, Object>) state.get("self");
        Map<String, Object> rope = (Map<String, Object>) ((Map<String, Object>) self.get("kit")).get("rope");
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");

        Map<String, Object> strongest = enemies.get(0);
        for (Map<String, Object> enemy : enemies) {
            if ((Integer) enemy.get("strength") > (Integer) strongest.get("strength")) {
                strongest = enemy;
            }
        }
        int k = ropeIndex(rope, (String) strongest.get("id"));
        if (k < 0) {
            return Command.use("tag").at((String) strongest.get("id"));
        }
        return Command.use("pull").args(k);
    }

    /** Return how many knots from the head the knot tied to target is (0 = head), or -1. */
    int ropeIndex(Map<String, Object> rope, String target) {
        return -1;
    }
}

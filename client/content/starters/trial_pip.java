import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/**
 * Trial: Pip. His kit has a rope, a linked list of knots each tied to an enemy:
 *   {"head": "r3", "nodes": {"r1": {"target": "e2", "next": null}, "r3": {"target": "e4", "next": "r1"}, ...}}
 * Command.use("pull").args(k) pulls the knot k places from the head (0 is the head)
 * and hits whoever it is tied to. The wiring finds the strongest enemy; write ropeIndex().
 */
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

    /** How many knots from the head the knot tied to target is (0 for the head), or -1 if none is. */
    @SuppressWarnings("unchecked")
    int ropeIndex(Map<String, Object> rope, String target) {
        Map<String, Object> nodes = (Map<String, Object>) rope.get("nodes");
        // TODO: start at rope.get("head") and follow "next", counting, until a knot's "target" is target.
        return nodes.isEmpty() ? -1 : 0;
    }
}

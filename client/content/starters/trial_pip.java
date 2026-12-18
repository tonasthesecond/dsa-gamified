import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/**
 * Trial: Pip. His kit holds a rope, which is a linked list of knots, each tied to an enemy:
 *   {"head": "r3", "nodes": {"r1": {"target": "e2", "next": null}, "r3": {"target": "e4", "next": "r1"}, ...}}
 * Command.use("pull").args(k) pulls the knot that's k places from the head (0 is the head)
 * and hits whoever that knot is tied to. The wiring already finds the strongest enemy, so
 * all that's left for you is ropeIndex(), which says where that enemy's knot is on the rope.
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

    /** Returns how many knots from the head the knot tied to target sits (0 for the head), or -1 if no knot is tied to it. */
    @SuppressWarnings("unchecked")
    int ropeIndex(Map<String, Object> rope, String target) {
        Map<String, Object> nodes = (Map<String, Object>) rope.get("nodes");
        // TODO: start at rope.get("head") and follow "next", counting as you go, until you reach
        // a knot whose "target" is the one you're looking for. The line below is only a placeholder.
        return nodes.isEmpty() ? -1 : 0;
    }
}

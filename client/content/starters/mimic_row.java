import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/**
 * 3-4 Mimic Row. A mimic's "body" is a sorted array plus a target:
 * {"kind": "sorted_array", "values": [3, 8, 15, ...], "target": 42}.
 * Send the index of the target as the crit, like .crit(2). The wiring is already done, so
 * all that's left for you is indexOf(). It should use binary search: compare the middle
 * value with the target, then keep only the half the target can be in.
 * The mimics cheap-shot whoever has the least hp, and the knight's taunt pulls that onto him.
 */
public class Submission implements Strategy {
    /**
     * This picks who goes into the fight. You can return up to 3 ids from the "id" of each Map in
     * scouting.get("roster"), as long as their wages add up to no more than scouting.get("budget").
     * Returning null means "use the level's own party", which is what happens until you change it.
     */
    public List<String> party(Map<String, Object> scouting) {
        return null;
    }

    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");
        Map<String, Object> enemy = enemies.get(0);
        Map<String, Object> body = (Map<String, Object>) enemy.get("body");
        List<Object> values = (List<Object>) body.get("values");
        int target = ((Number) body.get("target")).intValue();
        return Command.use("attack").at((String) enemy.get("id")).crit(indexOf(values, target));
    }

    /** Returns the index of target in the sorted values, counting from 0. The target is always somewhere in the row. */
    static int indexOf(List<Object> values, int target) {
        // TODO: start with lo = 0 and hi = size - 1. Look at mid = (lo + hi) / 2. If the middle
        // value is smaller than the target, move lo past mid. If it's larger, move hi past mid.
        // Repeat until you land on the target. The line below is only a placeholder.
        return 0;
    }
}

import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/**
 * 3-4 Mimic Row. A mimic's "body" is a sorted array and a target:
 * {"kind": "sorted_array", "values": [3, 8, 15, ...], "target": 42}.
 * Send the index of the target as the crit: .crit(2). The wiring is done;
 * write indexOf() with binary search: compare the middle value with the
 * target, then keep only the half the target can be in.
 * The mimics cheap-shot whoever has the least hp: taunt pulls it onto the knight.
 */
public class Submission implements Strategy {
    /** Who fights: up to 3 ids from scouting.get("roster"). null: the level's own party. */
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

    /** The index of target in the sorted values, from 0. The target is always there. */
    static int indexOf(List<Object> values, int target) {
        // TODO: lo = 0, hi = size - 1; look at mid = (lo + hi) / 2, then move lo or hi past it.
        return 0;
    }
}

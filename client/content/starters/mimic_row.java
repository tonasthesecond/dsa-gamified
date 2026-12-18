import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/**
 * 3-4 Mimic Row. A mimic's "body" is a sorted array and a target:
 * {"kind": "sorted_array", "values": [3, 8, 15, ...], "target": 42}.
 * Send the index of the target as the crit, like .crit(2). The wiring is already done;
 * what is left for you is indexOf(), which should use binary search: compare the middle
 * value with the target, then keep only the half the target can be in.
 * The mimics cheap-shot whoever has the least hp, and the knight's taunt pulls that onto him.
 */
public class Submission implements Strategy {
    /**
     * Who fights. Return up to 3 ids taken from the "id" of each Map in scouting.get("roster"),
     * keeping the total of their wages within scouting.get("budget"). Return null to use the
     * level's own party, which is what this does until you change it.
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

    /** Returns the index of target in the sorted values, counting from 0. The target is always in the row. */
    static int indexOf(List<Object> values, int target) {
        // TODO: start with lo = 0 and hi = size - 1. Look at mid = (lo + hi) / 2, then move lo or hi
        // past mid depending on whether the middle value is smaller or larger than the target.
        return 0;
    }
}

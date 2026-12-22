import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

public class Submission implements Strategy {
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

    // Binary search: halve the range each step.
    static int indexOf(List<Object> values, int target) {
        int lo = 0, hi = values.size() - 1;
        while (lo <= hi) {
            int mid = (lo + hi) / 2;
            int v = ((Number) values.get(mid)).intValue();
            if (v == target) return mid;
            if (v < target) lo = mid + 1; else hi = mid - 1;
        }
        return -1;
    }
}

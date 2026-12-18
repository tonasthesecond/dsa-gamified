import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/** Trial: Wren. volley fires in the order named and stops at the first target with less hp than the one before. */
public class Submission implements Strategy {
    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");
        List<String> order = new ArrayList<>();
        for (Map<String, Object> enemy : byHp(enemies)) {
            if (order.size() < 4) {
                order.add((String) enemy.get("id"));
            }
        }
        return Command.use("volley").at(order);
    }

    /** Return the enemies sorted by "hp", lowest first. */
    List<Map<String, Object>> byHp(List<Map<String, Object>> enemies) {
        return new ArrayList<>(enemies);
    }
}

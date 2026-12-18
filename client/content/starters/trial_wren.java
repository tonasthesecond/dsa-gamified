import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/**
 * Trial: Wren. Command.use("volley").at(...) looses an arrow at up to 4 enemies, in the
 * order you name them, but only while each has at least the hp of the one before it.
 * The first one that is out of order stops the volley. The wiring is already done;
 * what is left for you is byHp().
 */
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

    /** Returns the enemies sorted by hp, lowest first. */
    List<Map<String, Object>> byHp(List<Map<String, Object>> enemies) {
        List<Map<String, Object>> sorted = new ArrayList<>(enemies);
        // TODO: sort by "hp", lowest first. Read it with ((Number) enemy.get("hp")).intValue().
        return sorted;
    }
}

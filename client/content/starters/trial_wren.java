import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;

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

    // EDIT HERE: write this method. Return the enemies sorted by HP, lowest first. Work on a copy, not the original list.
    List<Map<String, Object>> byHp(List<Map<String, Object>> enemies) {
        // int hp = ((Number) enemies.get(i).get("hp")).intValue();
        // EDIT HERE: sort the copy and return it instead.
        return new ArrayList<>(enemies);
    }
}

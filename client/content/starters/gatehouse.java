import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/** 3-3 Gatehouse. rule "median" = median of every value in every enemy body. */
public class Submission implements Strategy {
    /** Picks who fights: ids from scouting.get("roster"), within "slots" and "budget". null keeps the level's party. */
    public List<String> party(Map<String, Object> scouting) {
        return null;
    }

    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");
        List<Integer> all = new ArrayList<>();
        for (Map<String, Object> enemy : enemies) {
            all.addAll(values((Map<String, Object>) enemy.get("body")));
        }
        return Command.use("attack").at((String) enemies.get(0).get("id")).rule("median", median(all));
    }

    /** Return the median of the values (the mean of the middle two when the count is even). */
    static double median(List<Integer> all) {
        return 0;
    }

    /** Every value in one body, whether an "array" or a "linked_list". */
    @SuppressWarnings("unchecked")
    static List<Integer> values(Map<String, Object> body) {
        List<Integer> found = new ArrayList<>();
        if (body.get("kind").equals("array")) {
            for (Object value : (List<Object>) body.get("values")) {
                found.add(((Number) value).intValue());
            }
        } else {
            for (Object node : ((Map<String, Object>) body.get("nodes")).values()) {
                found.add(((Number) ((Map<String, Object>) node).get("value")).intValue());
            }
        }
        return found;
    }
}

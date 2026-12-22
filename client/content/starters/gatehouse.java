import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;

public class Submission implements Strategy {
    // Optional. Return the ids of who fights, taken from scouting.get("roster"). null keeps the level's own team.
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

    // EDIT HERE: write this method. Return the median of the values: sort a copy, take the middle one (the mean of the middle two if the count is even).
    static double median(List<Integer> all) {
        // int v = all.get(i);
        // EDIT HERE: replace this return with the median.
        return 0;
    }

    // Done for you: every value in one body, array or linked list.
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

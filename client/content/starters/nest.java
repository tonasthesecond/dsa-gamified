import dsagame.api.Command;
import dsagame.api.Strategy;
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
        Map<String, Object> target = enemies.get(0);
        Map<String, Object> body = (Map<String, Object>) target.get("body");
        List<Object> values = (List<Object>) body.get("values");
        return Command.use("attack").at((String) target.get("id")).crit(minIndex(values));
    }

    // EDIT HERE: write this method. Return the index (counting from 0) of the smallest value.
    static int minIndex(List<Object> values) {
        // int v = ((Number) values.get(i)).intValue();
        // EDIT HERE: replace this return with the index of the smallest value.
        return 0;
    }
}

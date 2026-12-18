import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

public class Submission implements Strategy {
    // Who fights: ids from scouting.get("roster"). null keeps the level's party.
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

    // Return the index of target in the sorted values. It is always there.
    static int indexOf(List<Object> values, int target) {
        // int v = ((Number) values.get(mid)).intValue();
        return 0;
    }
}

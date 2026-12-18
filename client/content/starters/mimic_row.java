import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/** 3-4 Mimic Row. crit = index of the target in the sorted values. */
public class Submission implements Strategy {
    /** Picks who fights: ids from scouting.get("roster"), within "slots" and "budget". null keeps the level's party. */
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

    /** Return the index of target in the sorted values. It is always present. */
    static int indexOf(List<Object> values, int target) {
        return 0;
    }
}

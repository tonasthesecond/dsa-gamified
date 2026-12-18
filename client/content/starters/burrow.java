import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/** 2-1 Worm Burrow. crit = value of the middle node of the target's list. */
public class Submission implements Strategy {
    /** Picks who fights: ids from scouting.get("roster"), within "slots" and "budget". null keeps the level's party. */
    public List<String> party(Map<String, Object> scouting) {
        return null;
    }

    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");
        Map<String, Object> target = enemies.get(0);
        Map<String, Object> body = (Map<String, Object>) target.get("body");
        return Command.use("attack").at((String) target.get("id")).crit(middle(body));
    }

    /** body = {"head": "n2", "nodes": {"n2": {"value": 4, "next": "n5"}, ...}}. Return the middle node's value. */
    static int middle(Map<String, Object> body) {
        return 0;
    }
}

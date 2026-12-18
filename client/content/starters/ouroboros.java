import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/** 2-2 Ouroboros Pit. crit = id of the node the list loops back to, or null. */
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
        return Command.use("attack").at((String) target.get("id")).crit(cycleStart(body));
    }

    /** Same body shape as a worm's. Return the first node reached twice, or null if the list ends. */
    static String cycleStart(Map<String, Object> body) {
        return null;
    }
}

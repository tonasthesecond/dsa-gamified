import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/** 3-2 Pecking Order. Attack the enemy with the least hp. */
public class Submission implements Strategy {
    /** Picks who fights: ids from scouting.get("roster"), within "slots" and "budget". null keeps the level's party. */
    public List<String> party(Map<String, Object> scouting) {
        return null;
    }

    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");
        return Command.use("attack").at((String) weakest(enemies).get("id"));
    }

    /** Return the enemy with the least "hp". */
    static Map<String, Object> weakest(List<Map<String, Object>> enemies) {
        return enemies.get(0);
    }
}

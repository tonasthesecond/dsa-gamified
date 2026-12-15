import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/**
 * 3-2 Pecking Order. No answer to send: a hit on the enemy with the least hp
 * lands 50% harder. "enemies" is ordered by speed, not hp. Write weakest().
 * The goblins aim cheap_shot at your weakest unit: the knight's taunt pulls it
 * onto him, and the cleric's cleanse takes the slime's weaken off.
 */
public class Submission implements Strategy {
    /** Who fights: up to 3 ids from scouting.get("roster"). null: the level's own party. */
    public List<String> party(Map<String, Object> scouting) {
        return null;
    }

    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");
        return Command.use("attack").at((String) weakest(enemies).get("id"));
    }

    /** The living enemy with the least "hp". */
    static Map<String, Object> weakest(List<Map<String, Object>> enemies) {
        // TODO: compare ((Number) enemy.get("hp")).intValue() across all of them.
        return enemies.get(0);
    }
}

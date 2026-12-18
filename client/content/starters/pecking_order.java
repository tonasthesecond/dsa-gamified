import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/**
 * 3-2 Pecking Order. There is no answer to send here: an attack on the enemy with the
 * least hp simply lands 50% harder. "enemies" is ordered by speed, not by hp, so the
 * weakest one is not always first. The wiring is already done; what is left for you is weakest().
 * The goblins aim cheap_shot at your weakest unit. The knight's taunt pulls it onto him
 * instead, and the cleric's cleanse takes off the weaken that the slime's goo causes.
 */
public class Submission implements Strategy {
    /**
     * Who fights. Return up to 3 ids taken from the "id" of each Map in scouting.get("roster"),
     * keeping the total of their wages within scouting.get("budget"). Return null to use the
     * level's own party, which is what this does until you change it.
     */
    public List<String> party(Map<String, Object> scouting) {
        return null;
    }

    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");
        return Command.use("attack").at((String) weakest(enemies).get("id"));
    }

    /** Returns the enemy that has the least "hp" of all those still standing. */
    static Map<String, Object> weakest(List<Map<String, Object>> enemies) {
        // TODO: compare ((Number) enemy.get("hp")).intValue() across all of the enemies, not just the first.
        return enemies.get(0);
    }
}

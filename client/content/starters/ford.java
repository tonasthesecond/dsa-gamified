import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/**
 * 1-3 Wraith Ford. Wraiths drain your knight and heal themselves with it.
 * Keep the knight standing: on the cleric's turn, heal whoever is hurt.
 * The wiring is done; write hurtAlly().
 * More to try once it works: the knight's taunt makes every wraith aim at him
 * (state.get("self") has "statuses", such as {"taunt": {"turns": 2, ...}}),
 * and a wraith's "intent" says whom it drains next.
 */
public class Submission implements Strategy {
    /** Who fights: up to 3 ids from scouting.get("roster"). null: the level's own party. */
    public List<String> party(Map<String, Object> scouting) {
        return null;
    }

    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        Map<String, Object> self = (Map<String, Object>) state.get("self");
        List<Map<String, Object>> allies = (List<Map<String, Object>>) state.get("allies");
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");
        // decide() runs for each of your units: "self" says which one this call is for.
        if (self.get("id").equals("cleric")) {
            String hurt = hurtAlly(self, allies);
            if (hurt != null) {
                return Command.use("heal").at(hurt);
            }
        }
        return Command.use("attack").at((String) enemies.get(0).get("id"));
    }

    /**
     * The id of a unit on your side, the cleric itself or one of its allies,
     * whose hp is under half its maxHp; null when everyone is fine.
     * Each unit is a Map: {"id": "knight", "hp": 20, "maxHp": 34, ...}.
     */
    static String hurtAlly(Map<String, Object> self, List<Map<String, Object>> allies) {
        // TODO: look at self and every ally; return the first one under half hp.
        return null;
    }
}

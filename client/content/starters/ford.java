import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/**
 * 1-3 Wraith Ford. Wraiths drain your knight and heal themselves with it.
 * Keep the knight standing: on the cleric's turn, heal whoever is hurt.
 * The wiring is done; write hurtAlly().
 */
public class Submission implements Strategy {
    @SuppressWarnings("unchecked")
    public String decide(Map<String, Object> state) {
        Map<String, Object> self = (Map<String, Object>) state.get("self");
        List<Map<String, Object>> allies = (List<Map<String, Object>>) state.get("allies");
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");
        if (self.get("id").equals("cleric")) {
            String hurt = hurtAlly(self, allies);
            if (hurt != null) {
                return "heal " + hurt;
            }
        }
        return "attack " + enemies.get(0).get("id");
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

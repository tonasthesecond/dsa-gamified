import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/**
 * 1-3 Wraith Ford. The wraiths drain whoever moves first, which is your cleric, and they
 * heal themselves with whatever they take. So on the cleric's turn, she should heal whoever
 * is hurt instead of attacking. The wiring is already done, so all that's left for you is
 * hurtAlly().
 * Once that works, there's more to try. The knight's taunt makes every wraith aim at him
 * (a unit that's taunting shows it in its "statuses", like {"taunt": {"turns": 2, ...}}),
 * and each wraith's "intent" tells you whom it'll drain next.
 */
public class Submission implements Strategy {
    /**
     * This picks who goes into the fight. You can return up to 3 ids from the "id" of each Map in
     * scouting.get("roster"), as long as their wages add up to no more than scouting.get("budget").
     * Returning null means "use the level's own party", which is what happens until you change it.
     */
    public List<String> party(Map<String, Object> scouting) {
        return null;
    }

    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        Map<String, Object> self = (Map<String, Object>) state.get("self");
        List<Map<String, Object>> allies = (List<Map<String, Object>>) state.get("allies");
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");
        // decide() runs once for each of your units, and "self" tells you which one this call is for.
        if (self.get("id").equals("cleric")) {
            String hurt = hurtAlly(self, allies);
            if (hurt != null) {
                return Command.use("heal").at(hurt);
            }
        }
        return Command.use("attack").at((String) enemies.get(0).get("id"));
    }

    /**
     * Returns the id of the first unit on your side (the cleric herself included) whose hp
     * is under half of its maxHp, or null when everyone's doing fine.
     * Each unit is a Map like {"id": "knight", "hp": 20, "maxHp": 34, ...}.
     * "Under half" means hp * 2 < maxHp, which saves you from worrying about rounding.
     */
    static String hurtAlly(Map<String, Object> self, List<Map<String, Object>> allies) {
        // TODO: loop over allies (it already includes self) and return the id of the first unit
        // that's under half hp.
        return null;
    }
}

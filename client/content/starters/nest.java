import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/**
 * 3-1 Swarm Nest. A swarm's "body" is an array of numbers. Send the index of its smallest
 * value as the crit, like .crit(1). The wiring is already done, so all that's left for you
 * is minIndex().
 * Swarms sting, too. Poison shows up in a unit's "statuses" as {"poison": {"turns", "amount"}},
 * and the cleric's Command.use("cleanse").at("knight") takes it off.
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
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");
        Map<String, Object> target = enemies.get(0);
        Map<String, Object> body = (Map<String, Object>) target.get("body");
        // body = {"kind": "array", "values": [7, 2, 9, ...]}. A right crit redraws it, so read it again every turn.
        List<Object> values = (List<Object>) body.get("values");
        return Command.use("attack").at((String) target.get("id")).crit(minIndex(values));
    }

    /** Returns the index of the smallest value, counting from 0. The values are all different whole numbers. */
    static int minIndex(List<Object> values) {
        // TODO: go through the values once, keeping the index of the smallest one you've seen so far.
        // Read each value with ((Number) values.get(i)).intValue(). The line below is only a placeholder.
        return 0;
    }
}

import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/**
 * 3-1 Swarm Nest. A swarm's "body" is an array. Send the index of its smallest
 * value as the crit: .crit(1). The wiring is done; write minIndex().
 * Swarms sting: poison shows in a unit's "statuses" as {"poison": {"turns", "amount"}},
 * and the cleric's Command.use("cleanse").at("knight") takes it off.
 */
public class Submission implements Strategy {
    /** Who fights: up to 3 ids from scouting.get("roster"). null: the level's own party. */
    public List<String> party(Map<String, Object> scouting) {
        return null;
    }

    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");
        Map<String, Object> target = enemies.get(0);
        Map<String, Object> body = (Map<String, Object>) target.get("body");
        // body = {"kind": "array", "values": [7, 2, 9, ...]}; a right crit redraws it.
        List<Object> values = (List<Object>) body.get("values");
        return Command.use("attack").at((String) target.get("id")).crit(minIndex(values));
    }

    /** The index of the smallest value, from 0. Values are distinct whole numbers. */
    static int minIndex(List<Object> values) {
        // TODO: read each value with ((Number) values.get(i)).intValue().
        return 0;
    }
}

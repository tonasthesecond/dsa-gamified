import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/**
 * 2-1 Worm Burrow. Each worm's "body" is a linked list. Send its middle value
 * as the crit: Command.use("attack").at("e1").crit(4). The wiring is done; write middle().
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
        // The target's linked list; a right crit hits 50% harder and redraws it, so read it every turn.
        Map<String, Object> body = (Map<String, Object>) target.get("body");
        return Command.use("attack").at((String) target.get("id")).crit(middle(body));
    }

    /**
     * The value of the middle node, following next from head; with an even
     * length, the second of the two middles.
     *   body = {"head": "n2", "nodes": {"n2": {"value": 4, "next": "n5"}, ...}}
     * The nodes table is not in list order, and next is null at the tail.
     */
    @SuppressWarnings("unchecked")
    static int middle(Map<String, Object> body) {
        Map<String, Object> nodes = (Map<String, Object>) body.get("nodes");
        Object head = body.get("head");
        Map<String, Object> first = (Map<String, Object>) nodes.get(head);
        // TODO: walk the list from head and find the middle node.
        return ((Number) first.get("value")).intValue();
    }
}

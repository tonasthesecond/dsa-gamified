import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/**
 * 2-1 Worm Burrow. Each worm's "body" is a linked list. Send the value of its middle node
 * as the crit, like Command.use("attack").at("e1").crit(4), to hit it harder.
 * The wiring is already done; what is left for you is middle().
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
        Map<String, Object> target = enemies.get(0);
        // The target's linked list. A right crit hits 50% harder and also redraws the list,
        // so read it again on every turn instead of remembering the last answer.
        Map<String, Object> body = (Map<String, Object>) target.get("body");
        return Command.use("attack").at((String) target.get("id")).crit(middle(body));
    }

    /**
     * Returns the value of the middle node of the list, which you reach by starting at head
     * and following next. With an even number of nodes, the middle is the second of the two.
     *   body = {"head": "n2", "nodes": {"n2": {"value": 4, "next": "n5"}, ...}}
     * The nodes table is not in list order, and next is null at the tail.
     */
    @SuppressWarnings("unchecked")
    static int middle(Map<String, Object> body) {
        Map<String, Object> nodes = (Map<String, Object>) body.get("nodes");
        Object head = body.get("head");
        Map<String, Object> first = (Map<String, Object>) nodes.get(head);
        // TODO: walk the list from head and find the middle node. The code below only reads the
        // head node, which is a placeholder and is rarely the middle.
        return ((Number) first.get("value")).intValue();
    }
}

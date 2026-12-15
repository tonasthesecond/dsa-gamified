import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/**
 * 2-2 Ouroboros Pit. Each ouroboros's "body" is a linked list whose tail
 * usually links back to an earlier node. Send the id of the node where it
 * loops back as the crit, or null if the list ends: Command.use("attack").at("e1").crit("n4").
 * The wiring is done; write cycleStart().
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
        // Same shape as a worm's list, but following "next" may go round forever.
        Map<String, Object> body = (Map<String, Object>) target.get("body");
        return Command.use("attack").at((String) target.get("id")).crit(cycleStart(body));
    }

    /**
     * The id of the node where the list loops back: following next from
     * head, the first node you reach a second time. null when some next is
     * null, so the list ends.
     *   body = {"head": "n2", "nodes": {"n2": {"value": 4, "next": "n5"}, ...}}
     * Careful: walking until next is null never stops on a looped list.
     * A set of seen ids works; Floyd's slow and fast pointers need no set.
     */
    @SuppressWarnings("unchecked")
    static String cycleStart(Map<String, Object> body) {
        Map<String, Object> nodes = (Map<String, Object>) body.get("nodes");
        Object head = body.get("head");
        // TODO: find the node where the list loops back, or return null.
        return (String) head;
    }
}

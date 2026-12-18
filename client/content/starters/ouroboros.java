import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/**
 * 2-2 Ouroboros Pit. Each ouroboros's "body" is a linked list whose tail usually links
 * back to an earlier node. Send the id of the node where it loops back as the crit, or
 * null if the list really does end: Command.use("attack").at("e1").crit("n4").
 * The wiring is already done, so all that's left for you is cycleStart().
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
        // It has the same shape as a worm's list, except that following "next" can go round forever.
        Map<String, Object> body = (Map<String, Object>) target.get("body");
        return Command.use("attack").at((String) target.get("id")).crit(cycleStart(body));
    }

    /**
     * Returns the id of the node where the list loops back, which is the first node you
     * reach a second time when following next from head. Returns null when some next is
     * null, which means the list really does end.
     *   body = {"head": "n2", "nodes": {"n2": {"value": 4, "next": "n5"}, ...}}
     * Careful: if you walk until next is null, you'll never stop on a list that loops.
     * Keeping a set of the ids you've already seen works. So do Floyd's slow and fast
     * pointers, which need no set at all (the Ouroboros page in the Codex explains how).
     */
    @SuppressWarnings("unchecked")
    static String cycleStart(Map<String, Object> body) {
        Map<String, Object> nodes = (Map<String, Object>) body.get("nodes");
        Object head = body.get("head");
        // TODO: find the node where the list loops back, or return null if it ends.
        // The line below is only a placeholder, since it returns the head every time.
        return (String) head;
    }
}

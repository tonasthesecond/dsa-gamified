import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/**
 * 3-3 Gatehouse. Every attack needs the median of every value in every enemy body, or it
 * bounces off: .rule("median", 21.5). Bodies change after a crit, so compute it again on
 * every turn. The values are already gathered for you; what is left is median(). You can
 * also add crits from earlier levels to the same order: .crit(4).rule("median", 21.5).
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
        // Gather every value from every enemy's body, whether it is an array or a linked list.
        List<Integer> all = new ArrayList<>();
        for (Map<String, Object> enemy : enemies) {
            all.addAll(values((Map<String, Object>) enemy.get("body")));
        }
        return Command.use("attack").at((String) enemies.get(0).get("id")).rule("median", median(all));
    }

    /** Returns the middle value once sorted. With an even count, it is the mean of the two middle values (21.5, not 21). */
    static double median(List<Integer> all) {
        // TODO: sort a copy of the list, then pick the middle value (or the mean of the middle two).
        return all.get(0);
    }

    /** Returns every value in one body: an "array" body's values, or the values of a "linked_list" body's nodes. */
    @SuppressWarnings("unchecked")
    static List<Integer> values(Map<String, Object> body) {
        List<Integer> found = new ArrayList<>();
        if (body.get("kind").equals("array")) {
            for (Object value : (List<Object>) body.get("values")) {
                found.add(((Number) value).intValue());
            }
        } else {
            for (Object node : ((Map<String, Object>) body.get("nodes")).values()) {
                found.add(((Number) ((Map<String, Object>) node).get("value")).intValue());
            }
        }
        return found;
    }
}

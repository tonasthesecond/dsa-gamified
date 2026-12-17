import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashSet;
import java.util.List;
import java.util.Map;

/**
 * Wins every campaign level: the cleric heals anyone under half hp; everyone
 * else attacks the enemy with the least hp, with its crit and the median rule
 * answered. Same as _campaign_student "lowest" in smoke_battle.gd.
 */
public class Submission implements Strategy {
    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        Map<String, Object> me = (Map<String, Object>) state.get("self");
        List<Map<String, Object>> allies = (List<Map<String, Object>>) state.get("allies");
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");

        if (knows(me, "heal")) {
            List<Map<String, Object>> party = new ArrayList<>(allies);
            party.add(me);
            for (Map<String, Object> ally : party) {
                if (num(ally, "hp") * 2 < num(ally, "maxHp")) {
                    return Command.use("heal").at((String) ally.get("id"));
                }
            }
        }

        Map<String, Object> target = enemies.get(0);
        for (Map<String, Object> enemy : enemies) {
            if (num(enemy, "hp") < num(target, "hp")) {
                target = enemy;
            }
        }
        Command command = Command.use("attack").at((String) target.get("id"));

        Map<String, Object> crit = (Map<String, Object>) target.get("crit");
        if (crit != null) {
            Map<String, Object> body = (Map<String, Object>) target.get("body");
            List<Integer> found = values(body);
            if (crit.get("id").equals("middle")) {
                command.crit(found.get(found.size() / 2));
            } else if (crit.get("id").equals("cycle_start")) {
                command.crit(cycleStart(body));
            } else if (crit.get("id").equals("target_index")) {
                command.crit(binarySearch(found, ((Number) body.get("target")).intValue()));
            } else {
                command.crit(found.indexOf(Collections.min(found)));
            }
        }

        for (Map<String, Object> rule : (List<Map<String, Object>>) state.get("rules")) {
            if (rule.get("id").equals("median")) {
                List<Integer> all = new ArrayList<>();
                for (Map<String, Object> enemy : enemies) {
                    all.addAll(values((Map<String, Object>) enemy.get("body")));
                }
                Collections.sort(all);
                int half = all.size() / 2;
                double median = all.size() % 2 == 1 ? all.get(half) : (all.get(half - 1) + all.get(half)) / 2.0;
                command.rule("median", median);
            }
        }
        return command;
    }

    /** The index of target in the sorted list: look at the middle, keep the half it can be in. */
    private static int binarySearch(List<Integer> sorted, int target) {
        int lo = 0;
        int hi = sorted.size() - 1;
        while (lo <= hi) {
            int mid = (lo + hi) / 2;
            if (sorted.get(mid) == target) {
                return mid;
            } else if (sorted.get(mid) < target) {
                lo = mid + 1;
            } else {
                hi = mid - 1;
            }
        }
        return -1;
    }

    /** The id of the node a linked list loops back to, or null when it ends: Floyd's slow and fast pointers. */
    @SuppressWarnings("unchecked")
    private static Object cycleStart(Map<String, Object> body) {
        Map<String, Object> nodes = (Map<String, Object>) body.get("nodes");
        Object slow = body.get("head");
        Object fast = body.get("head");
        while (fast != null && next(nodes, fast) != null) {
            slow = next(nodes, slow);
            fast = next(nodes, next(nodes, fast));
            if (slow.equals(fast)) {
                slow = body.get("head");
                while (!slow.equals(fast)) {
                    slow = next(nodes, slow);
                    fast = next(nodes, fast);
                }
                return slow;
            }
        }
        return null;
    }

    @SuppressWarnings("unchecked")
    private static Object next(Map<String, Object> nodes, Object id) {
        return ((Map<String, Object>) nodes.get(id)).get("next");
    }

    /** An array's values, or a linked list's from head along next, each node once. */
    @SuppressWarnings("unchecked")
    private static List<Integer> values(Map<String, Object> body) {
        List<Integer> found = new ArrayList<>();
        if (body.get("kind").equals("array") || body.get("kind").equals("sorted_array")) {
            for (Object value : (List<Object>) body.get("values")) {
                found.add(((Number) value).intValue());
            }
            return found;
        }
        Map<String, Object> nodes = (Map<String, Object>) body.get("nodes");
        Object at = body.get("head");
        HashSet<Object> seen = new HashSet<>();
        while (at != null && seen.add(at)) {
            Map<String, Object> node = (Map<String, Object>) nodes.get(at);
            found.add(((Number) node.get("value")).intValue());
            at = node.get("next");
        }
        return found;
    }

    @SuppressWarnings("unchecked")
    private static boolean knows(Map<String, Object> unit, String moveId) {
        for (Map<String, Object> move : (List<Map<String, Object>>) unit.get("moves")) {
            if (move.get("id").equals(moveId)) {
                return true;
            }
        }
        return false;
    }

    private static int num(Map<String, Object> unit, String key) {
        return ((Number) unit.get(key)).intValue();
    }
}

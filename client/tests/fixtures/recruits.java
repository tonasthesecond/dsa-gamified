import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Map;

/**
 * Wins every recruit's trial, and picks the cleric then the knight in party().
 * Same as _recruit_student and the party_test student in smoke_battle.gd.
 */
public class Submission implements Strategy {
    @SuppressWarnings("unchecked")
    public List<String> party(Map<String, Object> scouting) {
        List<String> picked = new ArrayList<>();
        picked.add("cleric");
        picked.add("knight");
        return picked;
    }

    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        Map<String, Object> self = (Map<String, Object>) state.get("self");
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");
        String id = (String) self.get("id");
        if (id.equals("mira")) {
            int mana = (Integer) ((Map<String, Object>) self.get("kit")).get("mana");
            return mana >= 3 ? Command.use("fireball").at("e1") : Command.use("meditate");
        }
        if (id.equals("pip")) {
            Map<String, Object> strongest = enemies.get(0);
            for (Map<String, Object> enemy : enemies) {
                if ((Integer) enemy.get("strength") > (Integer) strongest.get("strength")) {
                    strongest = enemy;
                }
            }
            Map<String, Object> rope = (Map<String, Object>) ((Map<String, Object>) self.get("kit")).get("rope");
            Map<String, Object> nodes = (Map<String, Object>) rope.get("nodes");
            Object at = rope.get("head");
            int k = 0;
            while (at != null) {
                Map<String, Object> knot = (Map<String, Object>) nodes.get(at);
                if (knot.get("target").equals(strongest.get("id"))) {
                    return Command.use("pull").args(k);
                }
                at = knot.get("next");
                k++;
            }
            return Command.use("tag").at((String) strongest.get("id"));
        }
        if (id.equals("wren")) {
            List<Map<String, Object>> sorted = new ArrayList<>(enemies);
            Collections.sort(sorted, (a, b) -> {
                int byHp = Integer.compare((Integer) a.get("hp"), (Integer) b.get("hp"));
                return byHp != 0 ? byHp : ((String) a.get("id")).compareTo((String) b.get("id"));
            });
            List<String> order = new ArrayList<>();
            for (Map<String, Object> enemy : sorted) {
                if (order.size() < 4) {
                    order.add((String) enemy.get("id"));
                }
            }
            return Command.use("volley").at(order);
        }
        return Command.use("attack").at((String) enemies.get(0).get("id"));
    }
}

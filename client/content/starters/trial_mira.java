import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.Map;

public class Submission implements Strategy {
    // EDIT HERE: choose Mira's move for this turn. Fireball costs 3 mana, so check what she has first.
    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        Map<String, Object> self = (Map<String, Object>) state.get("self");
        Map<String, Object> kit = (Map<String, Object>) self.get("kit");
        int mana = ((Number) kit.get("mana")).intValue();
        // EDIT HERE: check her mana before you choose a move.
        return Command.use("fireball").at("e1");
    }
}

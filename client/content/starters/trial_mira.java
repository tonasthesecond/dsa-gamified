import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.Map;

/**
 * Trial: Mira. She has a kit: state.get("self").get("kit") is {"mana": 2, "maxMana": 6}.
 * Fireball costs 3 mana; with less it fizzles and the turn is lost. Meditate gets
 * 2 back, and 1 more comes back at the start of every turn.
 *   Command.use("fireball").at("e1")    Command.use("meditate")
 */
public class Submission implements Strategy {
    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        Map<String, Object> self = (Map<String, Object>) state.get("self");
        Map<String, Object> kit = (Map<String, Object>) self.get("kit");
        int mana = (Integer) kit.get("mana");
        // TODO: only cast when there is enough mana for it; otherwise meditate.
        return Command.use("fireball").at("e1");
    }
}

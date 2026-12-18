import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.Map;

/** Trial: Mira. self.get("kit") is {"mana": 2, "maxMana": 6}. */
public class Submission implements Strategy {
    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        Map<String, Object> self = (Map<String, Object>) state.get("self");
        Map<String, Object> kit = (Map<String, Object>) self.get("kit");
        int mana = (Integer) kit.get("mana");
        return Command.use("fireball").at("e1");
    }
}

import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.Map;

/**
 * Trial: Mira. She has a kit, which you read with state.get("self").get("kit"). For her it
 * looks like {"mana": 2, "maxMana": 6}. Fireball costs 3 mana, and if she has less, it
 * fizzles and the turn is wasted. Meditate gives 2 mana back, and 1 more comes back at the
 * start of every turn.
 *   Command.use("fireball").at("e1")    Command.use("meditate")
 * Chill costs 2 mana. It hits and also weakens its target, so that the target's hits do
 * 40% less for 2 turns: Command.use("chill").at("e1"). You can find each move's cost on
 * its Codex page.
 */
public class Submission implements Strategy {
    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        Map<String, Object> self = (Map<String, Object>) state.get("self");
        Map<String, Object> kit = (Map<String, Object>) self.get("kit");
        // How much mana Mira has right now. It changes every turn, so read it every turn.
        int mana = (Integer) kit.get("mana");
        // TODO: only cast Fireball when she has enough mana for it, and meditate otherwise.
        // The line below casts it every turn, which fizzles whenever she's short on mana.
        return Command.use("fireball").at("e1");
    }
}

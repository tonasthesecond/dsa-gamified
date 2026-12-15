import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.Map;

/**
 * 1-1 Training Yard. Every turn, the game calls decide() for your knight and
 * does exactly what it returns: a move, then who it is aimed at.
 *   Command.use("pass")              do nothing
 *   Command.use("attack").at("e1")   hit the enemy whose id is e1
 */
public class Submission implements Strategy {
    // decide() is called once per turn; "state" holds the whole battle (Codex, F1: The state).
    public Map<String, Object> decide(Map<String, Object> state) {
        // TODO: the dummy's id is "e1". Attack it.
        // Whatever you return here is what the knight does this turn.
        return Command.use("pass");
    }
}

import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.Map;

/**
 * 1-1 Training Yard. On every turn, the game calls decide() for your knight and
 * does exactly what it returns: a move, and then who that move is aimed at.
 *   Command.use("pass")              do nothing this turn
 *   Command.use("attack").at("e1")   attack the enemy whose id is e1 (the dummy)
 */
public class Submission implements Strategy {
    // decide() is called once per turn. "state" describes the whole battle: who is alive, their hp, and more.
    // The Codex (press F1) lists everything it holds, under "The state".
    public Map<String, Object> decide(Map<String, Object> state) {
        // TODO: replace the line below so that the knight attacks the dummy, whose id is "e1".
        // Whatever this method returns is exactly what the knight does this turn.
        return Command.use("pass");
    }
}

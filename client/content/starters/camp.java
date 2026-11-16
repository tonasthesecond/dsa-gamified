import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/**
 * 1-2 Goblin Camp. decide() runs once for each of your units on its turn.
 * Return a command: the move, then who it hits.
 *   Command.use("attack").at("e1")   Command.use("heal").at("knight")
 *   Command.use("block")             Command.use("pass")
 * state.get("self") is the unit deciding; "allies" and "enemies" are lists.
 */
public class Submission implements Strategy {
    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");
        return Command.use("attack").at((String) enemies.get(0).get("id"));
    }
}

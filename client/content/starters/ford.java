import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

public class Submission implements Strategy {
    // EDIT HERE: return a command for the unit in state.get("self").
    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        Map<String, Object> self = (Map<String, Object>) state.get("self");
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");
        // EDIT HERE: this attacks every turn, whatever happens. Make it decide.
        return Command.use("attack").at((String) enemies.get(0).get("id"));
    }
}

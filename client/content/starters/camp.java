import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

public class Submission implements Strategy {
    // EDIT HERE: return a command for the fighter in state.get("self"). Both fighters share this method.
    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        Map<String, Object> self = (Map<String, Object>) state.get("self");
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");
        // EDIT HERE: change this line to give each fighter its own command.
        return Command.use("attack").at((String) enemies.get(0).get("id"));
    }
}

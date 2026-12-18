import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/** 1-2 Goblin Camp. decide() runs once per unit; state.get("self") says which. */
public class Submission implements Strategy {
    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");
        return Command.use("attack").at((String) enemies.get(0).get("id"));
    }
}

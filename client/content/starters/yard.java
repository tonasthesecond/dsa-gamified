import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.Map;

public class Submission implements Strategy {
    // Return the knight's command, e.g. Command.use("attack").at("e1").
    public Map<String, Object> decide(Map<String, Object> state) {
        return Command.use("pass");
    }
}

import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.Map;

public class Submission implements Strategy {
    // EDIT HERE: return what the Knight does this turn, e.g. Command.use("attack").at("e1").
    public Map<String, Object> decide(Map<String, Object> state) {
        // EDIT HERE: replace pass with your command.
        return Command.use("pass");
    }
}

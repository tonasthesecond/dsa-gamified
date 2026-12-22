import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.Map;

public class Submission implements Strategy {
    public Map<String, Object> decide(Map<String, Object> state) {
        return Command.use("attack").at("e1");
    }
}

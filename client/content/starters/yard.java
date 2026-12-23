import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.Map;

public class Submission implements Strategy {
    public Map<String, Object> decide(Map<String, Object> state) {
        // EDIT HERE: change the line under this to
        // return Command.use("attack").at("e1");
        return Command.use("pass");
    }
}

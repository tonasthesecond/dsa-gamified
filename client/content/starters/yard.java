import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.Map;

public class Submission implements Strategy {
    // The game runs this on each of the Knight's turns and does what it returns.
    public Map<String, Object> decide(Map<String, Object> state) {
        // EDIT HERE: change the line under this to
        // return Command.use("attack").at("e1");
        return Command.use("pass");
    }
}

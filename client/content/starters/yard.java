import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.Map;

/** 1-1 Training Yard. Return the knight's command for this turn. */
public class Submission implements Strategy {
    public Map<String, Object> decide(Map<String, Object> state) {
        return Command.use("pass");
    }
}

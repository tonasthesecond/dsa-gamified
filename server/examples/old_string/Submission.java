import dsagame.api.Strategy;
import java.util.Map;

/** The old interface: decide returns a String. It must no longer compile. */
public class Submission implements Strategy {
    public String decide(Map<String, Object> state) {
        return "attack e1";
    }
}

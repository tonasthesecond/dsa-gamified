import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/** Returns a command holding something that isn't JSON-like, and a party that contains itself. */
public class Submission implements Strategy {
    @SuppressWarnings("unchecked")
    public List<String> party(Map<String, Object> scouting) {
        List<Object> loop = new java.util.ArrayList<>();
        loop.add(loop);
        return (List<String>) (List<?>) loop;
    }

    public Map<String, Object> decide(Map<String, Object> state) {
        return Command.use("attack").crit(new Object());
    }
}

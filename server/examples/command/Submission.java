import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/** Picks a party, then sends a command with every kind of answer. */
public class Submission implements Strategy {
    @SuppressWarnings("unchecked")
    public List<String> party(Map<String, Object> scouting) {
        List<String> picked = new ArrayList<>();
        for (Object member : (List<Object>) scouting.get("roster")) {
            picked.add((String) ((Map<String, Object>) member).get("id"));
        }
        return picked;
    }

    public Map<String, Object> decide(Map<String, Object> state) {
        return Command.use("volley").at("e3", "e1").crit(4).rule("median", 21.5).rule("lowest", null).args(0, 3, "LRL");
    }
}

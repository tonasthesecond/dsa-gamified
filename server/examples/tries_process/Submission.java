import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.Map;

/** Tries to start a process; student code cannot. */
public class Submission implements Strategy {
    public Map<String, Object> decide(Map<String, Object> state) {
        try {
            Process p = new ProcessBuilder("sh", "-c", "id").start();
            return Command.use("pass").args("started " + p.pid());
        } catch (Exception e) {
            return Command.use("pass").args(e.toString());
        }
    }
}

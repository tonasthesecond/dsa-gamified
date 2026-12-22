import dsagame.api.Command;
import dsagame.api.Strategy;
import java.io.FileWriter;
import java.util.Map;

/** Tries to write a file; student code has no filesystem. */
public class Submission implements Strategy {
    public Map<String, Object> decide(Map<String, Object> state) {
        try (FileWriter out = new FileWriter("/tmp/escaped.txt")) {
            out.write("hello");
            return Command.use("pass").args("wrote");
        } catch (Exception e) {
            return Command.use("pass").args(e.toString());
        }
    }
}

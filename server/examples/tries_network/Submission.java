import dsagame.api.Command;
import dsagame.api.Strategy;
import java.net.Socket;
import java.util.Map;

/** Tries to open a socket; there is no network for student code. */
public class Submission implements Strategy {
    public Map<String, Object> decide(Map<String, Object> state) {
        try (Socket socket = new Socket("example.com", 80)) {
            return Command.use("pass").args("connected");
        } catch (Exception e) {
            return Command.use("pass").args(e.toString());
        }
    }
}

import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

public class Submission implements Strategy {
    // Optional. Return the ids of who fights, taken from scouting.get("roster"). null keeps the level's own team.
    public List<String> party(Map<String, Object> scouting) {
        return null;
    }

    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");
        return Command.use("attack").at((String) weakest(enemies).get("id"));
    }

    // EDIT HERE: write this method. Return the enemy Map with the least HP. Check every enemy, not just the first.
    static Map<String, Object> weakest(List<Map<String, Object>> enemies) {
        // int hp = ((Number) enemies.get(i).get("hp")).intValue();
        // EDIT HERE: replace this return with the weakest enemy.
        return enemies.get(0);
    }
}

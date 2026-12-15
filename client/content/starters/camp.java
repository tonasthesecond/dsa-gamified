import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/**
 * 1-2 Goblin Camp. decide() runs once for each of your units on its turn.
 * Return a command: the move, then who it hits.
 *   Command.use("attack").at("e1")   Command.use("heal").at("knight")
 *   Command.use("block")             Command.use("pass")
 * state.get("self") is the unit deciding; "allies" and "enemies" are lists.
 * Each unit is a Map: "id", "hp", "maxHp", "strength", "speed", "intent"
 * (what an enemy does next, such as "cheap_shot cleric"), "statuses", "moves".
 * The goblin saves cheap_shot for whoever has the least hp; the slime's goo
 * weakens. Your knight also knows smite, cleave (two enemies) and taunt (draws
 * every enemy move onto him); the cleric knows heal and cleanse (takes poison
 * and weaken off). Click a unit on the stage for its Codex page.
 */
public class Submission implements Strategy {
    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        // The enemies still standing, fastest first; each is a Map like {"id": "e1", "hp": 9, ...}.
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");
        // Everyone attacks the first enemy. Try state.get("self").get("id") to give each unit its own move.
        return Command.use("attack").at((String) enemies.get(0).get("id"));
    }
}

import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.List;
import java.util.Map;

/**
 * 1-2 Goblin Camp. decide() runs once for each of your units, on that unit's own turn,
 * so this one method gives orders to both the knight and the cleric.
 * Return a command made of a move and, usually, who it's aimed at:
 *   Command.use("attack").at("e1")   Command.use("heal").at("knight")
 *   Command.use("block")             Command.use("pass")
 * state.get("self") is the unit being asked to decide right now. "allies" (your whole
 * side) and "enemies" (everyone still standing) are lists of Maps. Each unit's Map has
 * "id", "hp", "maxHp", "strength", "speed", "statuses" and "moves", plus "intent", which
 * is what an enemy plans to do next, such as "cheap_shot cleric".
 * Some things worth knowing: the goblins save cheap_shot for whoever has the least hp,
 * and the slime's goo weakens its target. Your knight also knows smite, cleave (it hits
 * two enemies) and taunt (it pulls every enemy's attack onto him). The cleric knows heal,
 * and cleanse, which removes poison and weaken. You can click a unit on the stage to open
 * its Codex page.
 */
public class Submission implements Strategy {
    @SuppressWarnings("unchecked")
    public Map<String, Object> decide(Map<String, Object> state) {
        // The enemies still standing, fastest first. Each one is a Map like {"id": "e1", "hp": 9, ...}.
        List<Map<String, Object>> enemies = (List<Map<String, Object>>) state.get("enemies");
        // For now, every unit just attacks the first enemy on the list. To give each unit its own
        // order, check ((Map<String, Object>) state.get("self")).get("id"), which is either
        // "knight" or "cleric".
        return Command.use("attack").at((String) enemies.get(0).get("id"));
    }
}

package dsagame.api;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.List;

/**
 * What one unit does: a move, who it is aimed at, and any answers. A
 * {@link Player} makes one with {@code attack(enemies[0])} or
 * {@code use("pull").args(2)}, and adds answers with {@code .crit(4)} and
 * {@code .rule("median", 21.5)}. It is a
 * plain {@code Map}, so you can also build one by hand or print it:
 *
 * <pre>
 * return Command.use("attack").at("e1");
 * return Command.use("attack").at("e1").crit(4).rule("median", 21.5);
 * return Command.use("brew").args(0, 3);
 * // the same as {move=attack, targets=[e1], crit=4, rules={median=21.5}}
 * </pre>
 */
public class Command extends LinkedHashMap<String, Object> {
    /** Starts a command for the move with this id, such as "attack" or "pass". */
    public static Command use(String move) {
        Command command = new Command();
        command.put("move", move);
        return command;
    }

    /** Aims the move at these unit ids, in order. */
    public Command at(String... targets) {
        put("targets", new ArrayList<Object>(Arrays.asList((Object[]) targets)));
        return this;
    }

    /** Aims the move at the ids in this list, in order. */
    public Command at(List<String> targets) {
        put("targets", new ArrayList<Object>(targets));
        return this;
    }

    /** The answer to the target's crit question: a number, a Node, or null. */
    public Command crit(Object answer) {
        put("crit", plain(answer));
        return this;
    }

    /** The answer to the level rule with this id, such as "median". */
    @SuppressWarnings("unchecked")
    public Command rule(String id, Object answer) {
        Object rules = get("rules");
        if (!(rules instanceof LinkedHashMap)) {
            rules = new LinkedHashMap<String, Object>();
            put("rules", rules);
        }
        ((LinkedHashMap<String, Object>) rules).put(id, plain(answer));
        return this;
    }

    /** A Node or a Unit is sent as its id; anything else as it is. */
    private static Object plain(Object answer) {
        if (answer instanceof Node) {
            return ((Node) answer).id;
        }
        return answer instanceof Unit ? ((Unit) answer).id : answer;
    }

    /** The move's own input, for a skill: {@code args(0, 3)}. */
    public Command args(Object... values) {
        List<Object> args = new ArrayList<Object>();
        for (Object value : values) {
            args.add(plain(value));
        }
        put("args", args);
        return this;
    }
}

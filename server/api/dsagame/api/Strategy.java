package dsagame.api;

import java.util.List;
import java.util.Map;

/**
 * The interface the game calls. Students extend {@link Player}, which
 * implements it with ready-made fields; a submission may also implement it
 * directly and read the state Map itself.
 *
 * <p>Your class must be called {@code Submission}, must be public, must live in
 * the default package (no {@code package} line), and must have a public no-arg
 * constructor. A fresh {@code Submission} is created for every battle, so
 * instance fields persist from one call to the next within a battle but never
 * leak into the next one.
 *
 * <p>The state is plain JSON-like data: a {@code Map} has {@code String} keys,
 * and every value is a {@code Map}, a {@code List}, a {@code String}, a
 * {@code Number}, a {@code Boolean} or {@code null}. A whole number arrives as
 * an {@code Integer} (a {@code Long} if it does not fit), any other number as a
 * {@code Double}.
 */
public interface Strategy {
    /**
     * Decide what one of your units does now.
     *
     * <p>Reading a key the state does not have throws an exception that names
     * the key, instead of returning null. Use {@code containsKey} to check for
     * a key that may be missing.
     *
     * @param state the battle as the game describes it to you
     * @return a command, most easily built with {@link Command}:
     *     {@code Command.use("attack").at("e1").crit(4)}. Any Map of plain
     *     JSON-like values works; returning null loses the battle
     */
    Map<String, Object> decide(Map<String, Object> state);

    /**
     * Pick who fights this battle, once, before the first turn.
     *
     * @param scouting the level, your roster, the enemies and the rules, as the
     *     game describes them before the fight
     * @return up to three ids from {@code scouting.get("roster")}, or null for
     *     the level's own party
     */
    default List<String> party(Map<String, Object> scouting) {
        return null;
    }
}

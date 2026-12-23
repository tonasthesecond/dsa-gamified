package dsagame.api;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Map;

/**
 * What a Submission extends. Fill in {@link #decide()}:
 *
 * <pre>
 * public Command decide() {
 *     return attack(enemies[0]);
 * }
 * </pre>
 *
 * <p>The fields are set again before every call. A fresh Submission is made
 * for every battle, so fields of your own last for that battle.
 */
public abstract class Player implements Strategy {
    /** The fighter whose turn it is; null in party(). */
    public Unit me;
    /** Your team, me included, fastest first; empty in party(). */
    public Unit[] allies = new Unit[0];
    /** The enemies still standing, fastest first. */
    public Unit[] enemies = new Unit[0];
    /** The turn number, from 1; 0 in party(). */
    public int turn;

    private Object[] rules = new Object[0];

    // --- What you write ---

    /** Returns what {@link #me} does now. */
    public abstract Command decide();

    /** Returns who fights, such as {@code team("knight", "mira")}, or null for the level's own party. */
    public String[] party() {
        return null;
    }

    // --- Orders ---

    /** Attacks an enemy. */
    public Command attack(Unit target) {
        return use("attack", target);
    }

    /** Attacks the enemy with this id, such as "e1". */
    public Command attack(String id) {
        return use("attack", id);
    }

    /** Heals an ally, or yourself. */
    public Command heal(Unit target) {
        return use("heal", target);
    }

    /** Heals the ally with this id, such as "knight". */
    public Command heal(String id) {
        return use("heal", id);
    }

    /** Guards yourself. */
    public Command block() {
        return use("block");
    }

    /** Does nothing. */
    public Command pass() {
        return use("pass");
    }

    /** Uses a move that takes no target, such as "meditate". */
    public Command use(String move) {
        return Command.use(move);
    }

    /** Uses a move on one or more units, in order. An array works too. */
    public Command use(String move, Unit... targets) {
        String[] ids = new String[targets.length];
        for (int i = 0; i < targets.length; i++) {
            if (targets[i] == null) {
                throw new IllegalArgumentException("the target of \"" + move + "\" is null");
            }
            ids[i] = targets[i].id;
        }
        return use(move, ids);
    }

    /** Uses a move on the units with these ids, in order. */
    public Command use(String move, String... ids) {
        return Command.use(move).at(ids);
    }

    /** The answer to party(): the ids of who fights. */
    public String[] team(String... ids) {
        return ids;
    }

    // --- Looking around ---

    /** Every number every enemy holds, unsorted. */
    public int[] allNumbers() {
        int count = 0;
        for (Unit enemy : enemies) {
            count += enemy.numbers.length;
        }
        int[] all = new int[count];
        int at = 0;
        for (Unit enemy : enemies) {
            for (int number : enemy.numbers) {
                all[at] = number;
                at++;
            }
        }
        return all;
    }

    /** True when this level has the rule with this id, such as "median". */
    public boolean hasRule(String id) {
        for (Object rule : rules) {
            if (id.equals(Read.text(Read.map(rule), "id"))) {
                return true;
            }
        }
        return false;
    }

    // --- How the game calls it ---

    /** The game calls this one; it fills the fields and calls {@link #decide()}. */
    @Override
    public final Map<String, Object> decide(Map<String, Object> state) {
        look(state);
        return decide();
    }

    /** The game calls this one; it fills the fields and calls {@link #party()}. */
    @Override
    public final List<String> party(Map<String, Object> scouting) {
        look(scouting);
        String[] picked = party();
        return picked == null ? null : new ArrayList<String>(Arrays.asList(picked));
    }

    private void look(Map<String, Object> state) {
        turn = Read.number(state, "turn");
        allies = units(state, "allies");
        enemies = units(state, "enemies");
        rules = Read.list(state, "rules");
        me = null;
        Map<String, Object> self = Read.map(Read.value(state, "self"));
        if (self == null) {
            return;
        }
        // The same object as in allies, so == works.
        for (Unit ally : allies) {
            if (ally.id.equals(Read.text(self, "id"))) {
                me = ally;
            }
        }
        if (me == null) {
            me = new Unit(self);
        }
    }

    private static Unit[] units(Map<String, Object> state, String key) {
        Object[] views = Read.list(state, key);
        Unit[] units = new Unit[views.length];
        for (int i = 0; i < views.length; i++) {
            units[i] = new Unit(Read.map(views[i]));
        }
        return units;
    }
}

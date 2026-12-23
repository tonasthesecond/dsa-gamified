package dsagame.api;

import java.util.LinkedHashMap;
import java.util.Map;

/** One fighter or monster, as it is right now. Changing a field changes nothing in the battle. */
public class Unit {
    /** Its short name in this battle, such as "e1" or "knight". */
    public String id;
    /** What it is, such as "goblin" or "mage". */
    public String kind;
    /** Its name on screen, such as "Goblin". */
    public String name;

    public int hp;
    public int maxHp;
    public int strength;
    public int magic;
    public int speed;
    /** Damage it absorbs before losing hp. */
    public int guard;

    /** The move an enemy will use and its target, such as "attack knight"; "" for your own team. */
    public String intent;

    /** The numbers of a monster that is an array; empty for the others. */
    public int[] values = new int[0];
    /** The number to find in a sorted array's values. */
    public int target;
    /** The first node of a monster that is a linked list; null for the others. */
    public Node head;

    /** Mira's mana, and the most she can have. */
    public int mana;
    public int maxMana;
    /** The first knot of Pip's rope; null when it is empty. */
    public Knot rope;

    /** Every number in its body, an array's or a list's, in no useful order. */
    final int[] numbers;
    private final Map<String, Object> statuses;

    Unit(Map<String, Object> view) {
        kind = Read.text(view, "unit");
        id = view.containsKey("id") ? Read.text(view, "id") : kind;
        name = Read.text(view, "name");
        hp = Read.number(view, "hp");
        maxHp = Read.number(view, "maxHp");
        strength = Read.number(view, "strength");
        magic = Read.number(view, "magic");
        speed = Read.number(view, "speed");
        guard = Read.number(view, "guard");
        intent = Read.text(view, "intent");
        statuses = Read.map(Read.value(view, "statuses"));

        Map<String, Object> body = Read.map(Read.value(view, "body"));
        Map<String, Object> table = body == null ? null : Read.map(Read.value(body, "nodes"));
        if (table != null) {
            head = nodes(table).get(Read.value(body, "head"));
            numbers = tableNumbers(table);
        } else if (body != null) {
            values = Read.numbers(body, "values");
            target = Read.number(body, "target");
            numbers = values.clone();
        } else {
            numbers = values;
        }

        Map<String, Object> kit = Read.map(Read.value(view, "kit"));
        if (kit != null) {
            mana = Read.number(kit, "mana");
            maxMana = Read.number(kit, "maxMana");
            rope = firstKnot(Read.map(Read.value(kit, "rope")));
        }
    }

    /** True when this is its id or its kind: {@code is("cleric")}, {@code is("goblin")}. */
    public boolean is(String name) {
        return name.equals(id) || name.equals(kind);
    }

    /** True while it has this status: "poison", "weaken" or "taunt". */
    public boolean has(String status) {
        return statuses != null && statuses.containsKey(status);
    }

    /** Such as "e1 Goblin 9/14 hp". */
    @Override
    public String toString() {
        return id + " " + name + " " + hp + "/" + maxHp + " hp";
    }

    // --- Building the lists ---

    private static Map<String, Node> nodes(Map<String, Object> table) {
        Map<String, Node> nodes = new LinkedHashMap<String, Node>();
        for (Map.Entry<String, Object> entry : table.entrySet()) {
            nodes.put(entry.getKey(), new Node(entry.getKey(), Read.number(Read.map(entry.getValue()), "value")));
        }
        for (Map.Entry<String, Object> entry : table.entrySet()) {
            nodes.get(entry.getKey()).next = nodes.get(Read.value(Read.map(entry.getValue()), "next"));
        }
        return nodes;
    }

    private static int[] tableNumbers(Map<String, Object> table) {
        int[] numbers = new int[table.size()];
        int at = 0;
        for (Object node : table.values()) {
            numbers[at] = Read.number(Read.map(node), "value");
            at++;
        }
        return numbers;
    }

    private static Knot firstKnot(Map<String, Object> rope) {
        if (rope == null) {
            return null;
        }
        Map<String, Object> table = Read.map(Read.value(rope, "nodes"));
        Map<String, Knot> knots = new LinkedHashMap<String, Knot>();
        for (Map.Entry<String, Object> entry : table.entrySet()) {
            knots.put(entry.getKey(), new Knot(entry.getKey(), Read.text(Read.map(entry.getValue()), "target")));
        }
        for (Map.Entry<String, Object> entry : table.entrySet()) {
            knots.get(entry.getKey()).next = knots.get(Read.value(Read.map(entry.getValue()), "next"));
        }
        return knots.get(Read.value(rope, "head"));
    }
}

import dsagame.api.*;
import java.util.*;

/** Reads every field the Player API has and answers with what it saw. */
public class Submission extends Player {
    int calls;

    public String[] party() {
        System.out.println("party: " + enemies.length + " " + enemies[0] + " me=" + me);
        return team("cleric", "knight");
    }

    public Command decide() {
        calls++;
        if (turn == 2) {
            return heal("knight");
        }
        if (turn == 3) {
            return use("volley", enemies).crit(null);
        }
        if (turn == 4) {
            Unit nobody = null;
            return attack(nobody);
        }

        Unit loop = enemies[0];
        Unit list = enemies[1];
        Unit row = enemies[2];
        Unit plain = enemies[3];

        System.out.println("calls " + calls + " turn " + turn);
        System.out.println("me " + me + " " + me.is("pip") + me.is("pathfinder") + me.is("knight") + (me == allies[1]));
        System.out.println("stats " + me.strength + " " + me.magic + " " + me.speed + " " + me.guard);
        System.out.println("statuses " + me.has("poison") + me.has("taunt") + plain.has("poison"));
        System.out.println("mana " + me.mana + "/" + me.maxMana + " and " + allies[0].mana);
        System.out.println("rope " + me.rope + " -> " + me.rope.next + " -> " + me.rope.next.next);
        System.out.println("intents [" + plain.intent + "] [" + me.intent + "]");
        System.out.println("row " + Arrays.toString(row.values) + " target " + row.target + " head " + row.head);
        System.out.println("list " + list.head + " -> " + list.head.next + " -> " + list.head.next.next);
        System.out.println("plain " + plain.head + plain.values.length + plain.rope);
        System.out.println("all " + Arrays.toString(allNumbers()));
        System.out.println("rules " + hasRule("median") + hasRule("lowest"));
        return attack(loop).crit(cycleStart(loop.head)).rule("median", 5.5).args(1, loop);
    }

    Node cycleStart(Node head) {
        HashSet<Node> seen = new HashSet<>();
        Node node = head;

        while (node != null) {
            if (seen.contains(node)) {
                return node;
            }
            seen.add(node);
            node = node.next;
        }
        return null;
    }
}

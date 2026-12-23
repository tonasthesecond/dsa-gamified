import dsagame.api.*;
import java.util.*;

public class Submission extends Player {
    public Command decide() {
        Unit enemy = enemies[0];
        Node answer = cycleStart(enemy.head);

        return attack(enemy).crit(answer);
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

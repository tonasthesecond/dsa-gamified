import dsagame.api.*;

public class Submission extends Player {
    public Command decide() {
        Unit enemy = enemies[0];
        Node answer = cycleStart(enemy.head);

        return attack(enemy).crit(answer);
    }

    // EDIT HERE: return the node where the loop starts, or null.
    // A node has .value and .next
    Node cycleStart(Node head) {
        return null;
    }
}

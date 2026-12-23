import dsagame.api.*;

public class Submission extends Player {
    public Command decide() {
        Unit enemy = enemies[0];
        int answer = middle(enemy.head);

        return attack(enemy).crit(answer);
    }

    // EDIT HERE: return the value of the middle node.
    // A node has .value and .next
    int middle(Node head) {
        return 0;
    }
}

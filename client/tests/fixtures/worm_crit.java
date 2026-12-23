import dsagame.api.*;

/** Attacks the worm with its middle value, so every attack crits. */
public class Submission extends Player {
    public Command decide() {
        Unit worm = enemies[0];

        return attack(worm).crit(middle(worm.head));
    }

    int middle(Node head) {
        int length = 0;
        for (Node node = head; node != null; node = node.next) {
            length++;
        }

        Node node = head;
        for (int i = 0; i < length / 2; i++) {
            node = node.next;
        }
        return node.value;
    }
}

import dsagame.api.*;

public class Submission extends Player {
    public Command decide() {
        Unit enemy = enemies[0];
        int answer = middle(enemy.head);

        return attack(enemy).crit(answer);
    }

    int middle(Node head) {
        Node slow = head;
        Node fast = head;

        while (fast != null && fast.next != null) {
            slow = slow.next;
            fast = fast.next.next;
        }
        return slow.value;
    }
}

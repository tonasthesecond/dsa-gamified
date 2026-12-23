import dsagame.api.*;
import java.util.*;

/**
 * Wins every campaign level: the cleric heals anyone under half hp; everyone
 * else attacks the enemy with the least hp, with its crit and the median rule
 * answered. Same as _campaign_student "lowest" in smoke_battle.gd.
 */
public class Submission extends Player {
    public Command decide() {
        if (me.is("cleric")) {
            for (Unit ally : allies) {
                if (ally.hp * 2 < ally.maxHp) {
                    return heal(ally);
                }
            }
        }

        Unit enemy = weakest();
        Command order = attack(enemy);

        if (enemy.is("worm")) {
            order.crit(middle(enemy.head));
        }
        if (enemy.is("ouroboros")) {
            order.crit(cycleStart(enemy.head));
        }
        if (enemy.is("swarm")) {
            order.crit(minIndex(enemy.values));
        }
        if (enemy.is("mimic_row")) {
            order.crit(indexOf(enemy.values, enemy.target));
        }
        if (hasRule("median")) {
            order.rule("median", median(allNumbers()));
        }
        return order;
    }

    Unit weakest() {
        Unit pick = enemies[0];
        for (Unit enemy : enemies) {
            if (enemy.hp < pick.hp) {
                pick = enemy;
            }
        }
        return pick;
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

    int minIndex(int[] values) {
        int best = 0;
        for (int i = 0; i < values.length; i++) {
            if (values[i] < values[best]) {
                best = i;
            }
        }
        return best;
    }

    int indexOf(int[] values, int target) {
        int low = 0;
        int high = values.length - 1;
        while (low < high) {
            int mid = (low + high) / 2;
            if (values[mid] < target) {
                low = mid + 1;
            } else {
                high = mid;
            }
        }
        return low;
    }

    double median(int[] numbers) {
        Arrays.sort(numbers);
        int half = numbers.length / 2;
        if (numbers.length % 2 == 1) {
            return numbers[half];
        }
        return (numbers[half - 1] + numbers[half]) / 2.0;
    }
}

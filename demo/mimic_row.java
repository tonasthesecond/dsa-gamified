import dsagame.api.*;

public class Submission extends Player {
    public Command decide() {
        Unit enemy = enemies[0];
        int answer = indexOf(enemy.values, enemy.target);

        return attack(enemy).crit(answer);
    }

    // Binary search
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
}

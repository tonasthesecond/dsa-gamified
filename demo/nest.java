import dsagame.api.*;

public class Submission extends Player {
    public Command decide() {
        Unit enemy = enemies[0];
        int answer = minIndex(enemy.values);

        return attack(enemy).crit(answer);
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
}

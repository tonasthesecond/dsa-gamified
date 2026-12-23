import dsagame.api.*;

public class Submission extends Player {
    public Command decide() {
        Unit enemy = enemies[0];
        int answer = minIndex(enemy.values);

        return attack(enemy).crit(answer);
    }

    // EDIT HERE: return the index of the smallest value.
    int minIndex(int[] values) {
        return 0;
    }
}

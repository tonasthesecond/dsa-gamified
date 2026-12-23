import dsagame.api.*;

public class Submission extends Player {
    public Command decide() {
        Unit enemy = enemies[0];
        int answer = indexOf(enemy.values, enemy.target);

        return attack(enemy).crit(answer);
    }

    // EDIT HERE: return the index of target.
    int indexOf(int[] values, int target) {
        return 0;
    }
}

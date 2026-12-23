import dsagame.api.*;

public class Submission extends Player {
    public Command decide() {
        Unit enemy = strongest();
        int k = ropeIndex(me.rope, enemy.id);

        if (k == -1) {
            return use("tag", enemy);
        }
        return use("pull").args(k);
    }

    // EDIT HERE: return the position of the knot tied to target, or -1.
    // A knot has .target and .next
    int ropeIndex(Knot rope, String target) {
        return -1;
    }

    Unit strongest() {
        Unit pick = enemies[0];

        for (Unit enemy : enemies) {
            if (enemy.strength > pick.strength) {
                pick = enemy;
            }
        }
        return pick;
    }
}

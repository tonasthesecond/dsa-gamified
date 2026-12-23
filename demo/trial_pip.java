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

    int ropeIndex(Knot rope, String target) {
        Knot knot = rope;
        int k = 0;

        while (knot != null) {
            if (knot.target.equals(target)) {
                return k;
            }
            knot = knot.next;
            k++;
        }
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

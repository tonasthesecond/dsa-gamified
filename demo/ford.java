import dsagame.api.*;

public class Submission extends Player {
    public Command decide() {
        if (me.is("cleric")) {
            for (Unit ally : allies) {
                if (ally.hp < ally.maxHp / 2) {
                    return heal(ally);
                }
            }
        }

        return attack(weakest());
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
}

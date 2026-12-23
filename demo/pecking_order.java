import dsagame.api.*;

public class Submission extends Player {
    public Command decide() {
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

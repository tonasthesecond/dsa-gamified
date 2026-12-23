import dsagame.api.*;

/**
 * Focuses one enemy at a time with the Knight's strongest move, and has the
 * Cleric heal whoever is badly hurt instead of attacking. Wins demo.
 */
public class Submission extends Player {
    public Command decide() {
        if (me.is("cleric")) {
            Unit hurt = mostHurt();
            if (hurt.hp * 5 < hurt.maxHp * 3) {
                return heal(hurt);
            }
            return attack(enemies[0]);
        }

        return use("smite", enemies[0]);
    }

    Unit mostHurt() {
        Unit worst = allies[0];
        for (Unit ally : allies) {
            if (ally.maxHp - ally.hp > worst.maxHp - worst.hp) {
                worst = ally;
            }
        }
        return worst;
    }
}

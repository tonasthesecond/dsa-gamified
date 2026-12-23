import dsagame.api.*;
import java.util.*;

/**
 * Wins every recruit's trial, and picks the cleric then the knight in party().
 * Same as _recruit_student and the party_test student in smoke_battle.gd.
 */
public class Submission extends Player {
    public String[] party() {
        return team("cleric", "knight");
    }

    public Command decide() {
        if (me.is("mira")) {
            return mira();
        }
        if (me.is("pip")) {
            return pip();
        }
        if (me.is("wren")) {
            return wren();
        }
        return attack(enemies[0]);
    }

    Command mira() {
        if (me.mana >= 3) {
            return use("fireball", enemies[0]);
        }
        return use("meditate");
    }

    Command pip() {
        Unit enemy = strongest();
        int k = 0;
        for (Knot knot = me.rope; knot != null; knot = knot.next) {
            if (knot.target.equals(enemy.id)) {
                return use("pull").args(k);
            }
            k++;
        }
        return use("tag", enemy);
    }

    Command wren() {
        Arrays.sort(enemies, (a, b) -> a.hp - b.hp);
        return use("volley", enemies);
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

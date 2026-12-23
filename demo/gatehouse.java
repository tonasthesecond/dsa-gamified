import dsagame.api.*;
import java.util.*;

public class Submission extends Player {
    public Command decide() {
        if (me.is("cleric")) {
            for (Unit ally : allies) {
                if (ally.hp < ally.maxHp / 2) {
                    return heal(ally);
                }
            }
        }

        double answer = median(allNumbers());

        return attack(enemies[0]).rule("median", answer);
    }

    double median(int[] numbers) {
        Arrays.sort(numbers);
        int half = numbers.length / 2;

        if (numbers.length % 2 == 1) {
            return numbers[half];
        }
        return (numbers[half - 1] + numbers[half]) / 2.0;
    }
}

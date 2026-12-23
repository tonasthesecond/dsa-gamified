import dsagame.api.*;
import java.util.*;

public class Submission extends Player {
    public Command decide() {
        double answer = median(allNumbers());

        return attack(enemies[0]).rule("median", answer);
    }

    // EDIT HERE: return the median.
    double median(int[] numbers) {
        return 0;
    }
}

import dsagame.api.*;
import java.util.*;

public class Submission extends Player {
    public Command decide() {
        return use("volley", byHp());
    }

    Unit[] byHp() {
        Arrays.sort(enemies, (a, b) -> a.hp - b.hp);
        return enemies;
    }
}

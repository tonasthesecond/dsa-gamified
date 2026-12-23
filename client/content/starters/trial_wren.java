import dsagame.api.*;
import java.util.*;

public class Submission extends Player {
    public Command decide() {
        return use("volley", byHp());
    }

    // EDIT HERE: return the enemies sorted by hp, lowest first.
    Unit[] byHp() {
        return enemies;
    }
}

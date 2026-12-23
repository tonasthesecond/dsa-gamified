import dsagame.api.*;

public class Submission extends Player {
    public Command decide() {
        // EDIT HERE
        return use("fireball", enemies[0]);
    }
}

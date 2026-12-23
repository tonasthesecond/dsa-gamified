import dsagame.api.*;

public class Submission extends Player {
    public Command decide() {
        return attack(enemies[0]);
    }
}

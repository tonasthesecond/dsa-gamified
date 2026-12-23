import dsagame.api.*;

public class Submission extends Player {
    public Command decide() {
        return attack(weakest());
    }

    // EDIT HERE: return the enemy with the least hp.
    Unit weakest() {
        return enemies[0];
    }
}

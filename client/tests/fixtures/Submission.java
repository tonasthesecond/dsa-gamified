import dsagame.api.*;

/** Attacks the first enemy every turn. Wins smoke. */
public class Submission extends Player {
    public Command decide() {
        return attack(enemies[0]);
    }
}

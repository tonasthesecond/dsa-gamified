import dsagame.api.*;

/** Misspells a field, which javac points at by its line in this file. */
public class Submission extends Player {
    public Command decide() {
        return attack(enemies[0].hpp);
    }
}

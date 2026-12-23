import dsagame.api.*;

public class Submission extends Player {
    public Command decide() {
        if (me.mana >= 3) {
            return use("fireball", enemies[0]);
        }
        return use("meditate");
    }
}

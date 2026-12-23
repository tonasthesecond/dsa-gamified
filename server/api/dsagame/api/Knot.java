package dsagame.api;

/** One knot of Pip's rope, a linked list. */
public class Knot {
    /** Its name on screen, such as "r2". */
    public String id;
    /** The id of the enemy it is tied to, such as "e4". */
    public String target;
    /** The knot after this one, or null at the end. */
    public Knot next;

    Knot(String id, String target) {
        this.id = id;
        this.target = target;
    }

    /** Such as "r2 (e4)". */
    @Override
    public String toString() {
        return id + " (" + target + ")";
    }
}

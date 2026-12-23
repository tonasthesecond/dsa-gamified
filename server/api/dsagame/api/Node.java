package dsagame.api;

/** One node of a linked list. */
public class Node {
    /** Its name on screen, such as "n3". */
    public String id;
    public int value;
    /** The node after this one, or null at the end. */
    public Node next;

    Node(String id, int value) {
        this.id = id;
        this.value = value;
    }

    /** Such as "n3 (7)"; never follows next, which may go round forever. */
    @Override
    public String toString() {
        return id + " (" + value + ")";
    }
}

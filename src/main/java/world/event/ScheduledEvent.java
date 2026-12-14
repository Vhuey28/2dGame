package world.event;

/**
 * A future event scheduled by world time. Used for
 * pregnancy completion, contract deadlines, treaty expiration,
 * truce expiration, caravan arrival estimates, construction
 * completion, scheme phase completion, etc.
 */
public class ScheduledEvent implements Comparable<ScheduledEvent> {
    public final long dueMinute;
    public final String type;
    public final long id;
    /** Optional detail payload for the event handler. */
    public final String detail;

    public ScheduledEvent(long id, long dueMinute, String type) {
        this(id, dueMinute, type, null);
    }

    public ScheduledEvent(long id, long dueMinute, String type, String detail) {
        this.id = id;
        this.dueMinute = dueMinute;
        this.type = type;
        this.detail = detail;
    }

    @Override
    public int compareTo(ScheduledEvent other) {
        return Long.compare(this.dueMinute, other.dueMinute);
    }
}
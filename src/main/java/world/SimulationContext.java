package world;

import world.event.EventBus;
import world.event.EventHistory;
import world.event.ScheduledEventQueue;

/**
 * Context provided to all simulation systems. Gives access to
 * world state, clock, random streams, event bus, and event history.
 */
public final class SimulationContext {
    private final WorldSimulation simulation;
    public final EventHistory eventHistory = new EventHistory();
    public final EventBus eventBus = new EventBus(eventHistory);
    public final java.util.Map<String, SeededRandom> randomStreams = new java.util.HashMap<>();
    /** UI notification messages queued this tick; cleared after snapshot capture. */
    public final java.util.List<CampaignSnapshot.MessageView> messageQueue = new java.util.ArrayList<>();
    private long nextMessageId = 1;
    /** Scheduled world events (shared with WorldSimulation's processing queue). */
    public final ScheduledEventQueue scheduledEvents;

    public SimulationContext(WorldSimulation simulation) {
        this.simulation = simulation;
        this.scheduledEvents = simulation.getScheduledEvents();
        // Initialize default random streams
        randomStreams.put("DEFAULT", new SeededRandom(WorldConfig.DEFAULT_SEED));
        randomStreams.put("DEMOGRAPHICS", new SeededRandom(WorldConfig.DEFAULT_SEED + 1));
        randomStreams.put("ECONOMY", new SeededRandom(WorldConfig.DEFAULT_SEED + 2));
        randomStreams.put("POLITICS", new SeededRandom(WorldConfig.DEFAULT_SEED + 3));
        randomStreams.put("MILITARY", new SeededRandom(WorldConfig.DEFAULT_SEED + 4));
        randomStreams.put("GENERATION", new SeededRandom(WorldConfig.DEFAULT_SEED + 5));
        randomStreams.put("DIPLOMACY", new SeededRandom(WorldConfig.DEFAULT_SEED + 6));
        randomStreams.put("CRIME", new SeededRandom(WorldConfig.DEFAULT_SEED + 7));
    }

    /** Adds a UI notification message to be included in the next snapshot. */
    public void postMessage(CampaignSnapshot.MessageView.Type type, String text, int ttlSeconds) {
        long minute = simulation.getClock().getWorldMinute();
        messageQueue.add(new CampaignSnapshot.MessageView(nextMessageId++, minute, type, text, ttlSeconds));
        // Paused campaigns can accumulate feedback; snapshots only need recent lines.
        while (messageQueue.size() > 40) messageQueue.remove(0);
    }

    public WorldClock getClock() {
        return simulation.getClock();
    }

    public WorldState getWorld() {
        return simulation.getWorld();
    }

    public WorldSimulation getSimulation() {
        return simulation;
    }

    /** Access the geography system (provinces, settlements, roads, etc.). */
    public world.geography.GeographySystem getGeography() {
        return simulation.getWorld().geography;
    }

    public SeededRandom getRandom(String streamName) {
        // Return the specific stream if it exists, otherwise return the DEFAULT stream.
        // This ensures unknown streams use the default sequence for reproducibility.
        return randomStreams.getOrDefault(streamName, randomStreams.get("DEFAULT"));
    }
}
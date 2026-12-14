package world;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import world.economy.Inventory;
import world.geography.Settlement;

/** Persistent strategic identity for the adventurer; money and cargo are canonical on the world party. */
public final class PlayerCampaignState {
    public enum KingdomRole { NONE, MERCENARY, LORD, KING }

    /** High-level player objectives that drive the campaign narrative. */
    public enum Objective {
        NONE("No objective"),
        ESTABLISH_FOOTHOLD("Establish a foothold: complete 3 contracts, earn 500 gold"),
        JOIN_REALM("Join a realm as a mercenary or lord"),
        GAIN_VASSALAGE("Gain a vassalage: earn a title and holding"),
        BECOME_RULER("Become a ruler: claim a throne or be elected"),
        UNITE_REALM("Unite the realm: control all settlements"),
        FORM_EMPIRE("Form an empire: multiple kingdoms under your crown"),
        DYNASTY_SURVIVAL("Secure your dynasty: have an educated heir"),
        LEGENDARY_WEALTH("Amass legendary wealth: 100,000 gold in treasury"),
        WORLD_CONQUEST("Conquer the known world: all realms vassalized");

        public final String description;
        Objective(String description) { this.description = description; }
    }

    /** Current campaign objective; updated automatically based on player tier. */
    public Objective currentObjective = Objective.NONE;
    /** Progress toward current objective (0.0 to 1.0). */
    public double objectiveProgress = 0.0;
    /** Whether the current objective has been completed (awaiting next tier). */
    public boolean objectiveCompleted = false;

    /**
     * How much of the current conquest the adventurer personally won: battles fought and
     * sieges stormed. Spent when a captured settlement is claimed as a personal holding, so
     * land goes to the person who took it rather than to whoever happens to be nearby.
     */
    public double conquestContribution;

    public final long personId;
    public final long householdId;
    public final long partyId;
    public long currentSettlementId;
    public final Inventory cargo;
    public int cargoCapacity = 40;
    /** Compatibility summary; scoped reputation maps are canonical. */
    public int reputation;
    public final Map<Long, Integer> settlementReputation = new HashMap<>();
    public final Map<Long, Integer> realmReputation = new HashMap<>();
    public final List<Long> acceptedContractIds = new ArrayList<>();
    /** Realm service is explicit so mercenary/lord status survives travel and saves. */
    public Long affiliatedRealmId;
    public KingdomRole kingdomRole = KingdomRole.NONE;

    /** Army the adventurer personally commands; null while unattached. */
    public Long commandedArmyId;
    /** Titles the adventurer personally holds: conquered fiefs and granted lordships. */
    public final List<Long> titleIds = new ArrayList<>();
    /** Minute the adventurer is released from captivity; null while free. */
    public Long captiveUntilMinute;
    public Long captorRealmId;
    public long ransomCoins;

    /** Player movement is free cross-country; ROAD remains for journeys loaded from older saves. */
    public enum TravelMode { ROAD, CROSS_COUNTRY }

    /**
     * Continuous campaign-map travel. New journeys are direct cross-country
     * movement to a map coordinate, optionally entering a settlement at the
     * end. Road journeys from older saves retain the settlement-id route:
     * {@code travelRouteIndex} is the settlement currently being approached,
     * and {@code travelSegmentProgress} is the fraction travelled from
     * route[index - 1] to route[index].
     *
     * <p>{@code currentSettlementId} remains the last settlement the party
     * actually entered, even while travelling or camped in the field. The
     * separate {@code atSettlement} flag records physical presence there so
     * market, recruiting, contract, and local-scene actions cannot be used
     * remotely from the countryside.</p>
     */
    public boolean atSettlement = true;
    public boolean traveling;
    public TravelMode travelMode = TravelMode.CROSS_COUNTRY;
    public Long travelDestinationSettlementId;
    public double travelDestinationX = Double.NaN;
    public double travelDestinationY = Double.NaN;
    public final List<Long> travelRouteSettlementIds = new ArrayList<>();
    public int travelRouteIndex;
    public double travelSegmentProgress;
    public double travelSpeedPerHour = 10.0;
    public long travelLastMinute = Long.MIN_VALUE;

    /** True while a well-formed cross-country or legacy road journey is in progress. */
    public boolean isTraveling() {
        if (!traveling) return false;
        if (travelMode == TravelMode.CROSS_COUNTRY) {
            return Double.isFinite(travelDestinationX)
                    && Double.isFinite(travelDestinationY);
        }
        return travelDestinationSettlementId != null
                && travelRouteSettlementIds.size() >= 2
                && travelRouteIndex >= 1
                && travelRouteIndex < travelRouteSettlementIds.size();
    }

    /** Clears all transient journey state without moving the party. */
    public void clearTravel() {
        traveling = false;
        travelMode = TravelMode.CROSS_COUNTRY;
        travelDestinationSettlementId = null;
        travelDestinationX = Double.NaN;
        travelDestinationY = Double.NaN;
        travelRouteSettlementIds.clear();
        travelRouteIndex = 0;
        travelSegmentProgress = 0.0;
        travelLastMinute = Long.MIN_VALUE;
    }

    /** True while the adventurer is a prisoner of war at the given world minute. */
    public boolean isCaptiveAt(long minute) {
        return captiveUntilMinute != null && minute < captiveUntilMinute;
    }

    /** Days of captivity remaining, rounded up. Zero when free. */
    public int captiveDaysRemaining(long minute) {
        if (!isCaptiveAt(minute)) return 0;
        long remaining = captiveUntilMinute - minute;
        return (int) ((remaining + WorldConfig.MINUTES_PER_DAY - 1) / WorldConfig.MINUTES_PER_DAY);
    }

    public PlayerCampaignState(long personId, long householdId, long partyId,
            long currentSettlementId, Inventory partyCargo) {
        this.personId = personId;
        this.householdId = householdId;
        this.partyId = partyId;
        this.currentSettlementId = currentSettlementId;
        this.cargo = partyCargo;
    }

    public int remainingCapacity() {
        return Math.max(0, cargoCapacity - cargo.totalQuantity());
    }

    public int reputationAtSettlement(long settlementId) {
        return settlementReputation.getOrDefault(settlementId, 0);
    }

    public void changeSettlementReputation(long settlementId, int amount) {
        settlementReputation.merge(settlementId, amount, Integer::sum);
        reputation = settlementReputation.values().stream().mapToInt(Integer::intValue).sum();
    }

    /** Recomputes the current objective and progress based on player state. */
    public void updateObjective(WorldState world, long currentMinute) {
        Objective old = currentObjective;
        long partyGold = 0;
        WorldParty party = world.parties.get(partyId);
        if (party != null) partyGold = party.money.copperCoins;

        int titlesHeld = titleIds.size();
        boolean isRuler = false;
        Realm playerRealm = null;
        if (affiliatedRealmId != null) {
            playerRealm = world.realms.get(affiliatedRealmId);
            if (playerRealm != null && playerRealm.rulerPersonId != null
                    && playerRealm.rulerPersonId == personId) {
                isRuler = true;
            }
        }
        int realmCount = 0;
        if (isRuler) {
            for (Realm r : world.realms.values()) {
                if (r.rulerPersonId != null && r.rulerPersonId == personId) realmCount++;
            }
        }
        int controlledSettlements = 0;
        for (Settlement s : world.geography.getSettlements().values()) {
            if (s.controllerRealmId != null && isRuler && playerRealm != null
                    && s.controllerRealmId == playerRealm.id) controlledSettlements++;
        }
        int totalSettlements = world.geography.getSettlements().size();

        // Determine objective tier
        if (kingdomRole == KingdomRole.NONE) {
            currentObjective = Objective.ESTABLISH_FOOTHOLD;
            int contractsDone = acceptedContractIds.size();
            objectiveProgress = Math.min(1.0, (contractsDone * 0.25) + (partyGold / 2000.0));
        } else if (kingdomRole == KingdomRole.MERCENARY && !isRuler && titlesHeld == 0) {
            currentObjective = Objective.GAIN_VASSALAGE;
            objectiveProgress = Math.min(1.0, (partyGold / 5000.0) + (reputation / 200.0));
        } else if ((kingdomRole == KingdomRole.LORD || titlesHeld > 0) && !isRuler) {
            currentObjective = Objective.BECOME_RULER;
            objectiveProgress = Math.min(1.0, (realmReputation.values().stream().mapToInt(Integer::intValue).max().orElse(0) / 100.0));
        } else if (isRuler && realmCount == 1 && controlledSettlements < totalSettlements) {
            currentObjective = Objective.UNITE_REALM;
            objectiveProgress = totalSettlements > 0 ? Math.min(1.0, controlledSettlements / (double) totalSettlements) : 0.0;
        } else if (isRuler && realmCount >= 2) {
            currentObjective = Objective.FORM_EMPIRE;
            objectiveProgress = Math.min(1.0, realmCount / 5.0);
        } else if (isRuler && realmCount >= 1) {
            // Check for heir
            Person player = world.people.get(personId);
            boolean hasHeir = false;
            if (player != null) {
                for (Person p : world.people.values()) {
                    if (p.fatherId == personId || p.motherId == personId) {
                        if (!p.isChild(currentMinute) && p.skills.learning > 30) {
                            hasHeir = true;
                            break;
                        }
                    }
                }
            }
            currentObjective = hasHeir ? Objective.LEGENDARY_WEALTH : Objective.DYNASTY_SURVIVAL;
            objectiveProgress = hasHeir ? Math.min(1.0, partyGold / 100000.0) : 0.5;
        } else {
            currentObjective = Objective.NONE;
            objectiveProgress = 0.0;
        }

        if (old != currentObjective) {
            objectiveCompleted = false;
            objectiveProgress = 0.0;
        }
        if (objectiveProgress >= 1.0 && !objectiveCompleted) {
            objectiveCompleted = true;
        }
    }
}

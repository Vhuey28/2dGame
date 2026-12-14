package world;

import java.util.ArrayList;
import java.util.List;

import world.economy.Inventory;
import world.economy.MoneyAccount;
import world.geography.WorldPosition;

/** Persistent strategic party record. Local sprites are only presentation adapters for this state. */
public final class WorldParty {
    public final long id;
    public final List<Long> memberPersonIds = new ArrayList<>();
    public final Inventory cargo = new Inventory();
    public final MoneyAccount money = new MoneyAccount();
    public int cargoCapacity = 40;
    public Long currentSettlementId;
    public Long destinationSettlementId;
    public WorldPosition position;
    public PartyState state = PartyState.AT_SETTLEMENT;

    /** Aggregate party morale, 0-100. Derived from companion loyalty and bonds. */
    public int morale = 60;
    /** How the party travels: affects speed and how eagerly it meets enemies. */
    public PartyStance stance = PartyStance.DEFENSIVE;
    /** World minute of the last camp made in the field. */
    public long lastCampMinute = Long.MIN_VALUE;

    public WorldParty(long id, long leaderPersonId, long settlementId) {
        this.id = id;
        this.memberPersonIds.add(leaderPersonId);
        this.currentSettlementId = settlementId;
    }

    public int remainingCapacity() {
        return Math.max(0, cargoCapacity - cargo.totalQuantity());
    }

    public enum PartyState { AT_SETTLEMENT, TRAVELING, IN_FIELD, LOCAL_SCENE }

    /** Travel doctrine chosen by the player. */
    public enum PartyStance {
        AGGRESSIVE("Aggressive", 1.08, 1.35),
        DEFENSIVE("Defensive", 1.00, 1.00),
        EVASIVE("Evasive", 1.15, 0.65),
        SCOUT("Scouting", 1.05, 1.20);

        public final String label;
        /** Multiplier applied to the party's base travel speed. */
        public final double travelSpeedMultiplier;
        /** Multiplier applied to the radius at which hostile armies make contact. */
        public final double encounterRadiusMultiplier;

        PartyStance(String label, double travelSpeedMultiplier, double encounterRadiusMultiplier) {
            this.label = label;
            this.travelSpeedMultiplier = travelSpeedMultiplier;
            this.encounterRadiusMultiplier = encounterRadiusMultiplier;
        }
    }
}

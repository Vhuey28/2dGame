package world;

import world.economy.GoodType;

/** Persistent simulation-generated work offer with explicit completion and failure terms. */
public final class Contract {
    public final long id;
    public final ContractType type;
    public final long issuerSettlementId;
    public final long destinationSettlementId;
    public final long createdMinute;
    public final long deadlineMinute;
    public final long rewardCoins;
    public final long penaltyCoins;
    public final GoodType requiredGood;
    public final int requiredQuantity;
    /** Why this work exists and how urgently it needs doing. */
    public String issueReason = "Local notice-board request";
    public int urgency = 50;
    public ContractStatus status = ContractStatus.OPEN;
    public Long takerPartyId;
    public long resolvedMinute = -1L;
    public long escrowCoins;
    /** Multi-stage work: 0 for a standalone offer, otherwise shared chain identity. */
    public long chainId;
    public int chainStep;
    public int chainLength;

    public Contract(long id, ContractType type, long issuerSettlementId, long destinationSettlementId,
            long createdMinute, long deadlineMinute, long rewardCoins, long penaltyCoins,
            GoodType requiredGood, int requiredQuantity) {
        this.id = id;
        this.type = type;
        this.issuerSettlementId = issuerSettlementId;
        this.destinationSettlementId = destinationSettlementId;
        this.createdMinute = createdMinute;
        this.deadlineMinute = deadlineMinute;
        this.rewardCoins = rewardCoins;
        this.penaltyCoins = penaltyCoins;
        this.requiredGood = requiredGood;
        this.requiredQuantity = requiredQuantity;
    }

    public enum ContractType {
        DELIVER_GOODS, DELIVER_MESSAGE, ESCORT_ROUTE,
        /** Hunt a named outlaw or monster threatening the destination. */
        BOUNTY,
        /** Look into a rumour, crime scene or ruin; may unlock follow-up work. */
        INVESTIGATE,
        /** Guard a VIP rather than cargo. */
        ESCORT_VIP,
        /** Broker peace between feuding factions. */
        MEDIATE
    }
    public enum ContractStatus { OPEN, ACTIVE, COMPLETED, FAILED, EXPIRED }
}

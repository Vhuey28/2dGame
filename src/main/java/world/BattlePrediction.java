package world;

import world.economy.GoodType;
import world.military.Regiment;

/**
 * Prediction result for a potential battle between two armies.
 */
public final class BattlePrediction {
    public final long attackerArmyId;
    public final long defenderArmyId;
    public final int attackerStrength;
    public final int defenderStrength;
    public final double attackerMorale;
    public final double defenderMorale;
    public final double attackerFatigue;
    public final double defenderFatigue;
    public final int attackerGrain;
    public final int defenderGrain;
    public final double terrainModifier; // 0.5 to 1.5
    public final double supplyModifier;  // 0.5 to 1.2
    public final double winProbability;  // 0.0 to 1.0
    public final String assessment;      // Human-readable summary

    public BattlePrediction(long attackerArmyId, long defenderArmyId,
            int attackerStrength, int defenderStrength,
            double attackerMorale, double defenderMorale,
            double attackerFatigue, double defenderFatigue,
            int attackerGrain, int defenderGrain,
            double terrainModifier, double supplyModifier,
            double winProbability, String assessment) {
        this.attackerArmyId = attackerArmyId;
        this.defenderArmyId = defenderArmyId;
        this.attackerStrength = attackerStrength;
        this.defenderStrength = defenderStrength;
        this.attackerMorale = attackerMorale;
        this.defenderMorale = defenderMorale;
        this.attackerFatigue = attackerFatigue;
        this.defenderFatigue = defenderFatigue;
        this.attackerGrain = attackerGrain;
        this.defenderGrain = defenderGrain;
        this.terrainModifier = terrainModifier;
        this.supplyModifier = supplyModifier;
        this.winProbability = winProbability;
        this.assessment = assessment;
    }
}
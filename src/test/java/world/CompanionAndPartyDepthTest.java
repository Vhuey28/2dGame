package world;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.nio.file.Files;
import java.nio.file.Path;

import org.junit.jupiter.api.Test;

import world.command.CommandResult;

/** Phase 2: adventurer companions, party stance/morale, camping and local activities. */
class CompanionAndPartyDepthTest {

    private static final long SEED = 12345L;

    @Test
    void recruitingAssignsSpecialtyQuestAndMorale() {
        CampaignSession session = new CampaignSession(SEED);
        Person recruit = findRecruitable(session);
        session.enterLocalScene();

        CommandResult result = session.recruitCompanion(recruit.id);
        assertTrue(result.accepted, result.message);

        assertTrue(recruit.isCompanion());
        assertNotNull(recruit.companionRole);
        assertNotEquals(Person.CompanionRole.NONE, recruit.companionRole);
        assertNotNull(recruit.companionTrait);
        assertTrue(recruit.loyalty >= 0 && recruit.loyalty <= 100);
        assertNotEquals(Person.CompanionQuestType.NONE, recruit.companionQuest.type);
        assertTrue(recruit.companionQuest.goal >= 1);

        CampaignSnapshot snapshot = session.getSnapshot();
        assertTrue(snapshot.player.companionCount >= 1);
        assertTrue(snapshot.player.partyMorale >= 0 && snapshot.player.partyMorale <= 100);
        assertNotNull(snapshot.player.partyStance);
        assertTrue(snapshot.player.encounterRadiusMultiplier > 0.0);

        CampaignSnapshot.PersonView view = snapshot.people.stream()
                .filter(person -> person.id == recruit.id)
                .findFirst().orElse(null);
        assertNotNull(view);
        assertTrue(view.companion);
        assertEquals(recruit.companionRole.name(), view.companionRole);
        assertTrue(view.questGoal >= 1);
        assertTrue(view.questSummary.length() > 0);
    }

    @Test
    void stanceChangesContactRadiusAndTravelSpeed() {
        CampaignSession session = new CampaignSession(SEED);
        WorldParty party = session.getWorld().parties.get(session.getPlayerState().partyId);

        assertTrue(session.setPartyStance(WorldParty.PartyStance.AGGRESSIVE).accepted);
        assertEquals(WorldParty.PartyStance.AGGRESSIVE, party.stance);
        double aggressiveRadius = session.getSnapshot().player.encounterRadiusMultiplier;

        assertTrue(session.setPartyStance(WorldParty.PartyStance.EVASIVE).accepted);
        double evasiveRadius = session.getSnapshot().player.encounterRadiusMultiplier;

        assertEquals(1.35, aggressiveRadius, 1e-9);
        assertEquals(0.65, evasiveRadius, 1e-9);
        assertTrue(aggressiveRadius > evasiveRadius);

        long current = session.getPlayerState().currentSettlementId;
        java.util.List<Long> others = session.getWorld().geography.getSettlements().values().stream()
                .map(settlement -> settlement.id)
                .filter(id -> id != current)
                .limit(2)
                .toList();
        assertEquals(2, others.size());

        assertTrue(session.setPartyStance(WorldParty.PartyStance.AGGRESSIVE).accepted);
        assertTrue(session.beginTravelTo(others.get(0)).accepted);
        double aggressiveSpeed = session.getPlayerState().travelSpeedPerHour;

        assertTrue(session.setPartyStance(WorldParty.PartyStance.EVASIVE).accepted);
        assertTrue(session.beginTravelTo(others.get(1)).accepted);
        double evasiveSpeed = session.getPlayerState().travelSpeedPerHour;

        assertTrue(evasiveSpeed > aggressiveSpeed,
                "evasive stance should trade contact risk for speed: "
                        + evasiveSpeed + " vs " + aggressiveSpeed);
    }

    @Test
    void campingInTheFieldRestoresHealthAndRecordsCamp() {
        CampaignSession session = new CampaignSession(SEED);
        PlayerCampaignState player = session.getPlayerState();
        WorldParty party = session.getWorld().parties.get(player.partyId);
        Person adventurer = session.getWorld().people.get(player.personId);

        player.clearTravel();
        player.atSettlement = false;
        party.state = WorldParty.PartyState.IN_FIELD;
        adventurer.health.healthLevel = 50.0;
        adventurer.health.clamp();

        CommandResult result = session.makeCamp();
        assertTrue(result.accepted, result.message);
        assertTrue(party.lastCampMinute >= 0L);
        assertEquals(session.getSnapshot().worldMinute, party.lastCampMinute);
        assertTrue(adventurer.health.healthLevel > 50.0,
                "camp should heal an injured adventurer, health=" + adventurer.health.healthLevel);
    }

    @Test
    void localActivitiesChangeStateAndPostFeedback() {
        CampaignSession session = new CampaignSession(SEED);
        PlayerCampaignState player = session.getPlayerState();
        Household household = session.getWorld().households.get(player.householdId);
        household.account.add(500L);

        int reputationBefore = player.reputation;
        CommandResult donation = session.donateToTemple(60);
        assertTrue(donation.accepted, donation.message);
        assertTrue(player.reputation > reputationBefore,
                "temple donation should raise local reputation");

        long coinsBefore = household.account.copperCoins;
        CommandResult gamble = session.gamble(10);
        assertTrue(gamble.accepted, gamble.message);
        assertNotEquals(coinsBefore, household.account.copperCoins,
                "gambling should change the purse by the stake");

        CommandResult rumors = session.gatherRumors();
        assertTrue(rumors.accepted, rumors.message);
        assertTrue(rumors.message.startsWith("Rumours:"));
        assertTrue(session.getSnapshot().messages.stream()
                        .anyMatch(message -> message.text.startsWith("Rumours:")),
                "rumours should be queued as a UI message");
    }

    @Test
    void companionProgressAndPartyStateSurviveSaveAndLoad() throws Exception {
        CampaignSession session = new CampaignSession(SEED);
        Person recruit = findRecruitable(session);
        session.enterLocalScene();
        assertTrue(session.recruitCompanion(recruit.id).accepted);
        assertTrue(session.setPartyStance(WorldParty.PartyStance.SCOUT).accepted);

        Path directory = Files.createTempDirectory("companion-save-test");
        Path save = directory.resolve("campaign.ccq");
        session.save(save);
        CampaignSession loaded = CampaignSession.load(save);

        Person loadedCompanion = loaded.getWorld().people.get(recruit.id);
        assertNotNull(loadedCompanion);
        assertTrue(loadedCompanion.isCompanion());
        assertEquals(recruit.companionRole, loadedCompanion.companionRole);
        assertEquals(recruit.companionTrait, loadedCompanion.companionTrait);
        assertEquals(recruit.companionQuest.type, loadedCompanion.companionQuest.type);
        assertEquals(recruit.loyalty, loadedCompanion.loyalty);

        WorldParty loadedParty = loaded.getWorld().parties.get(loaded.getPlayerState().partyId);
        assertEquals(WorldParty.PartyStance.SCOUT, loadedParty.stance);
        assertTrue(loadedParty.morale >= 0 && loadedParty.morale <= 100);

        CampaignSnapshot.PersonView view = loaded.getSnapshot().people.stream()
                .filter(person -> person.id == recruit.id)
                .findFirst().orElse(null);
        assertNotNull(view);
        assertTrue(view.companion);
        assertFalse(view.questSummary.isBlank());
    }

    private static Person findRecruitable(CampaignSession session) {
        long settlementId = session.getPlayerState().currentSettlementId;
        long minute = session.getSnapshot().worldMinute;
        return session.getWorld().people.values().stream()
                .filter(candidate -> candidate.id != session.getPlayerState().personId)
                .filter(candidate -> candidate.currentSettlementId != null
                        && candidate.currentSettlementId == settlementId)
                .filter(candidate -> candidate.alive && !candidate.isChild(minute))
                .filter(candidate -> candidate.type != Person.PersonType.NOBLE
                        && candidate.type != Person.PersonType.SOLDIER
                        && candidate.type != Person.PersonType.CHILD)
                .filter(candidate -> candidate.travelingPartyId == null)
                .filter(candidate -> candidate.opinionOfPlayer > -60)
                .findFirst().orElseThrow();
    }
}

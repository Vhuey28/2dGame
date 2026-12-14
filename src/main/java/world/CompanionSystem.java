package world;

import java.util.ArrayList;
import java.util.List;
import java.util.Objects;

/**
 * Headless companion progression: specialties, personal quests, inter-party
 * bonds, loyalty and aggregate morale.
 *
 * <p>Companions are ordinary {@link Person} records owned by the world; this
 * system only adds adventuring state. CampaignSession forwards the player's
 * actions (battles, contracts, arrivals, camps, conversation) so the Swing UI
 * never owns progression rules.</p>
 */
public final class CompanionSystem {
    private final SimulationContext context;
    private final WorldState world;

    public CompanionSystem(SimulationContext context) {
        this.context = context;
        this.world = context.getWorld();
    }

    /**
     * Assigns a specialty, trait, loyalty and personal quest the first time a
     * person joins the party. Re-recruiting a former companion keeps their
     * existing progression.
     */
    public void initializeCompanion(Person person, WorldParty party, long minute) {
        if (person == null || party == null) return;
        if (!person.isCompanion()) {
            person.companionRole = chooseRole(person);
            person.companionTrait = chooseTrait(person);
            person.loyalty = clamp((int) Math.round(35.0
                    + person.personality.loyalty * 0.30
                    + person.opinionOfPlayer * 0.25));
            person.companionXp = 0;
            person.companionQuest = createQuest(person.companionRole);
            person.companionQuest.startedMinute = minute;
        }
        recomputeRelationships(party);
        recomputeMorale(party, minute);
    }

    /** Records a battlefield victory shared with the party. */
    public void onBattleWon(WorldParty party, long minute) {
        advanceQuest(party, Person.CompanionQuestType.WIN_BATTLES, 1, minute);
    }

    /** Records a completed contract for every companion who wants paid work. */
    public void onContractCompleted(WorldParty party, long minute) {
        advanceQuest(party, Person.CompanionQuestType.COMPLETE_CONTRACTS, 1, minute);
    }

    /** Records arrival at a settlement, counting each place once per quest. */
    public void onSettlementVisited(WorldParty party, long settlementId, long minute) {
        for (Person companion : companions(party)) {
            Person.CompanionQuest quest = companion.companionQuest;
            if (quest.type != Person.CompanionQuestType.VISIT_SETTLEMENTS
                    || quest.completed) continue;
            if (Objects.equals(quest.lastSettlementId, settlementId)) continue;
            quest.lastSettlementId = settlementId;
            progressQuest(companion, 1, minute);
        }
        recomputeMorale(party, minute);
    }

    /** Records a night shared around the fire. */
    public void onCamp(WorldParty party, long minute) {
        advanceQuest(party, Person.CompanionQuestType.CAMP_TOGETHER, 1, minute);
        for (Person companion : companions(party)) {
            companion.loyalty = clamp(companion.loyalty + 1);
        }
        recomputeMorale(party, minute);
    }

    /** Re-evaluates reputation quests, relationships, quest completion and morale. */
    public void refresh(WorldParty party, int totalReputation, long minute) {
        if (party == null) return;
        for (Person companion : companions(party)) {
            Person.CompanionQuest quest = companion.companionQuest;
            if (quest.type == Person.CompanionQuestType.EARN_REPUTATION && !quest.completed) {
                quest.progress = Math.max(quest.progress, Math.max(0, totalReputation));
                if (quest.progress >= quest.goal) completeQuest(companion, party, minute);
            }
        }
        recomputeRelationships(party);
        recomputeMorale(party, minute);
    }

    /** A compact, player-facing summary of a companion's personal goal. */
    public String questSummary(Person person) {
        if (person == null || !person.isCompanion()
                || person.companionQuest == null
                || person.companionQuest.type == Person.CompanionQuestType.NONE) {
            return "No personal goal";
        }
        Person.CompanionQuest quest = person.companionQuest;
        if (quest.description == null || quest.description.isBlank()) return "No personal goal";
        if (quest.completed) return quest.description + " ✓";
        return quest.description + " (" + Math.min(quest.progress, quest.goal) + "/" + quest.goal + ")";
    }

    /** Mean bond between this companion and everyone else in the party. */
    public int averageBond(Person person, WorldParty party) {
        if (person == null || party == null) return 50;
        int total = 0;
        int count = 0;
        for (Long memberId : party.memberPersonIds) {
            if (memberId == null || memberId == person.id) continue;
            Person member = world.people.get(memberId);
            if (member == null || !member.isCompanion()) continue;
            total += person.opinionOfCompanion(member.id);
            count++;
        }
        return count == 0 ? 50 : clamp(total / count);
    }

    public int averageLoyalty(WorldParty party) {
        List<Person> list = companions(party);
        if (list.isEmpty()) return 0;
        int total = 0;
        for (Person person : list) total += person.loyalty;
        return total / list.size();
    }

    public int companionCount(WorldParty party) {
        return companions(party).size();
    }

    private void advanceQuest(WorldParty party, Person.CompanionQuestType type, int amount, long minute) {
        if (amount <= 0) return;
        for (Person companion : companions(party)) {
            if (companion.companionQuest.type != type || companion.companionQuest.completed) continue;
            progressQuest(companion, amount, minute);
        }
        recomputeMorale(party, minute);
    }

    private void progressQuest(Person companion, int amount, long minute) {
        Person.CompanionQuest quest = companion.companionQuest;
        quest.progress = Math.min(quest.goal, quest.progress + Math.max(1, amount));
        if (quest.progress >= quest.goal) completeQuest(companion, null, minute);
    }

    private void completeQuest(Person companion, WorldParty party, long minute) {
        Person.CompanionQuest quest = companion.companionQuest;
        if (quest.completed) return;
        quest.completed = true;
        companion.loyalty = clamp(companion.loyalty + 15);
        companion.companionXp += 100;
        companion.rememberPlayerInteraction(8,
                "You helped them finish: " + quest.description, minute);
        switch (companion.companionRole) {
            case WARRIOR -> {
                companion.skills.martial = Math.min(100, companion.skills.martial + 5);
                companion.skills.leadership = Math.min(100, companion.skills.leadership + 2);
            }
            case RANGER -> {
                companion.skills.intrigue = Math.min(100, companion.skills.intrigue + 4);
                companion.skills.martial = Math.min(100, companion.skills.martial + 2);
            }
            case SCHOLAR -> {
                companion.skills.learning = Math.min(100, companion.skills.learning + 5);
                companion.skills.medicine = Math.min(100, companion.skills.medicine + 2);
            }
            case DIPLOMAT -> {
                companion.skills.diplomacy = Math.min(100, companion.skills.diplomacy + 5);
                companion.skills.learning = Math.min(100, companion.skills.learning + 2);
            }
            case ROGUE -> {
                companion.skills.intrigue = Math.min(100, companion.skills.intrigue + 5);
                companion.skills.trade = Math.min(100, companion.skills.trade + 2);
            }
            default -> { }
        }
        context.postMessage(CampaignSnapshot.MessageView.Type.EVENT,
                companion.givenName + " " + companion.familyName + " completes a personal goal: "
                        + quest.description + ". Loyalty and skills rise.",
                14);
        if (party != null) recomputeMorale(party, minute);
    }

    private void recomputeRelationships(WorldParty party) {
        List<Person> list = companions(party);
        for (int i = 0; i < list.size(); i++) {
            for (int j = i + 1; j < list.size(); j++) {
                Person first = list.get(i);
                Person second = list.get(j);
                int target = compatibility(first, second);
                first.setOpinionOfCompanion(second.id,
                        blend(first.opinionOfCompanion(second.id), target));
                second.setOpinionOfCompanion(first.id,
                        blend(second.opinionOfCompanion(first.id), target));
            }
        }
    }

    private void recomputeMorale(WorldParty party, long minute) {
        if (party == null) return;
        List<Person> list = companions(party);
        if (list.isEmpty()) {
            party.morale = 60;
            return;
        }
        int loyalty = 0;
        int bonds = 0;
        int bondCount = 0;
        for (Person companion : list) {
            loyalty += companion.loyalty;
            for (Long memberId : party.memberPersonIds) {
                if (memberId == null || memberId == companion.id) continue;
                Person member = world.people.get(memberId);
                if (member == null || !member.isCompanion()) continue;
                bonds += companion.opinionOfCompanion(member.id);
                bondCount++;
            }
        }
        int averageLoyalty = loyalty / list.size();
        int averageBond = bondCount == 0 ? 50 : bonds / bondCount;
        int target = 25 + averageLoyalty * 45 / 100 + averageBond * 25 / 100;
        if (party.lastCampMinute != Long.MIN_VALUE
                && minute - party.lastCampMinute <= WorldConfig.MINUTES_PER_DAY) {
            target += 8;
        }
        // Ease toward the target so one bad event does not swing the whole party.
        party.morale = clamp((party.morale * 2 + clamp(target)) / 3);
    }

    private List<Person> companions(WorldParty party) {
        List<Person> list = new ArrayList<>();
        if (party == null) return list;
        for (Long memberId : party.memberPersonIds) {
            Person person = memberId == null ? null : world.people.get(memberId);
            if (person != null && person.alive && person.isCompanion()) list.add(person);
        }
        return list;
    }

    private static Person.CompanionRole chooseRole(Person person) {
        PersonSkills skills = person.skills;
        int warrior = skills.martial * 2 + skills.leadership;
        int ranger = skills.intrigue + skills.martial + skills.medicine / 2;
        int scholar = skills.learning * 2 + skills.medicine + skills.stewardship;
        int diplomat = skills.diplomacy * 2 + skills.learning + skills.stewardship;
        int rogue = skills.intrigue * 2 + skills.trade + skills.martial / 2;

        Person.CompanionRole bestRole = Person.CompanionRole.WARRIOR;
        int best = warrior;
        if (ranger > best) {
            best = ranger;
            bestRole = Person.CompanionRole.RANGER;
        }
        if (scholar > best) {
            best = scholar;
            bestRole = Person.CompanionRole.SCHOLAR;
        }
        if (diplomat > best) {
            best = diplomat;
            bestRole = Person.CompanionRole.DIPLOMAT;
        }
        if (rogue > best) {
            bestRole = Person.CompanionRole.ROGUE;
        }
        return bestRole;
    }

    private static Person.CompanionTrait chooseTrait(Person person) {
        Personality personality = person.personality;
        if (personality.compassion >= 65.0) return Person.CompanionTrait.KIND;
        if (personality.bravery >= 65.0) return Person.CompanionTrait.BOLD;
        if (personality.patience >= 62.0) return Person.CompanionTrait.CAUTIOUS;
        if (personality.ambition >= 68.0) return Person.CompanionTrait.AMBITIOUS;
        return Person.CompanionTrait.STEADY;
    }

    private static Person.CompanionQuest createQuest(Person.CompanionRole role) {
        Person.CompanionQuest quest = new Person.CompanionQuest();
        switch (role) {
            case WARRIOR -> {
                quest.type = Person.CompanionQuestType.WIN_BATTLES;
                quest.goal = 3;
                quest.description = "Win 3 battles beside the party";
            }
            case RANGER -> {
                quest.type = Person.CompanionQuestType.VISIT_SETTLEMENTS;
                quest.goal = 4;
                quest.description = "Scout 4 different settlements";
            }
            case SCHOLAR -> {
                quest.type = Person.CompanionQuestType.COMPLETE_CONTRACTS;
                quest.goal = 3;
                quest.description = "Complete 3 contracts to fund their research";
            }
            case DIPLOMAT -> {
                quest.type = Person.CompanionQuestType.EARN_REPUTATION;
                quest.goal = 25;
                quest.description = "Earn 25 reputation through good deeds";
            }
            case ROGUE -> {
                quest.type = Person.CompanionQuestType.CAMP_TOGETHER;
                quest.goal = 3;
                quest.description = "Share 3 nights around the campfire";
            }
            default -> { }
        }
        return quest;
    }

    private static int compatibility(Person first, Person second) {
        double social = (first.personality.sociability + second.personality.sociability) / 2.0;
        double compassion = (first.personality.compassion + second.personality.compassion) / 2.0;
        double ambitionGap = Math.abs(first.personality.ambition - second.personality.ambition);
        int traitBonus = first.companionTrait == second.companionTrait ? 8 : 0;
        return clamp((int) Math.round(35.0 + social * 0.25 + compassion * 0.10
                - ambitionGap * 0.20 + traitBonus));
    }

    private static int blend(int current, int target) {
        if (current == 0) return target;
        return clamp((int) Math.round(current * 0.7 + target * 0.3));
    }

    private static int clamp(int value) {
        return Math.max(0, Math.min(100, value));
    }
}

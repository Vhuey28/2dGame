package world;

import world.event.ScheduledEvent;
import world.event.ScheduledEventQueue;
import world.event.WorldEvent;
import world.economy.MarketSystem;
import world.economy.ProductionSystem;
import world.economy.HouseholdConsumptionSystem;
import world.economy.TaxSystem;
import world.economy.FamineSystem;
import world.economy.EmploymentSystem;
import world.economy.HouseholdTradeSystem;
import world.economy.Inventory;
import world.economy.MoneyAccount;
import world.trade.TradeSystem;
import world.politics.KingdomStrategySystem;
import world.politics.PoliticsSystem;
import world.politics.Claim;
import world.politics.Title;
import world.diplomacy.DiplomacySystem;
import world.military.MilitarySystem;
import world.military.WarSystem;

/**
 * The simulation orchestrator. Advances time, processes scheduled events,
 * and publishes events. Does not depend on Swing, sprites, or audio —
 * it is the headless core that GamePanel can call but not control.
 */
public class WorldSimulation {
    private final WorldClock clock;
    private final WorldState world;
    private final SimulationContext context;
    private final ScheduledEventQueue scheduledEvents = new ScheduledEventQueue();
    private double accumulatedWorldMinutes = 0.0;
    private final SimulationProfile profile = new SimulationProfile();

    // New systems for Phase 2: Food Economy
    private final MarketSystem marketSystem;
    private final ProductionSystem productionSystem;
    private final HouseholdConsumptionSystem householdConsumptionSystem;
    private final TaxSystem taxSystem;
    private final FamineSystem famineSystem;
    private final DemographicSystem demographicSystem;
    private final EmploymentSystem employmentSystem;
    private final HouseholdTradeSystem householdTradeSystem;
    private final TradeSystem tradeSystem;
    private final PoliticsSystem politicsSystem;
    private final DiplomacySystem diplomacySystem;
    private final MilitarySystem militarySystem;
    private final WarSystem warSystem;
    private final ScheduleSystem scheduleSystem;
    private final CrimeSystem crimeSystem;
    private final SettlementPressureSystem settlementPressureSystem;
    private final PersonGoalSystem personGoalSystem;
    private final KingdomStrategySystem kingdomStrategySystem;
    private final ContractSystem contractSystem;

    public WorldSimulation(WorldClock clock, WorldState world) {
        this.clock = clock;
        this.world = world;
        this.context = new SimulationContext(this);

        // Initialize new systems
        this.marketSystem = new MarketSystem(world.geography.getSettlements());
        this.productionSystem = new ProductionSystem(this.marketSystem);
        this.householdConsumptionSystem = new HouseholdConsumptionSystem(world.households, world.people);
        this.taxSystem = new TaxSystem(context);
        this.famineSystem = new FamineSystem(world.households, world.people, world.geography, context);
        this.demographicSystem = new DemographicSystem(context);
        this.employmentSystem = new EmploymentSystem(context);
        this.householdTradeSystem = new HouseholdTradeSystem(context);
        this.tradeSystem = new TradeSystem(context);
        this.politicsSystem = new PoliticsSystem(context);
        this.diplomacySystem = new DiplomacySystem(context);
        this.militarySystem = new MilitarySystem(context);
        this.warSystem = new WarSystem(context, militarySystem);
        this.scheduleSystem = new ScheduleSystem(world);
        this.crimeSystem = new CrimeSystem(context);
        this.settlementPressureSystem = new SettlementPressureSystem(context);
        this.personGoalSystem = new PersonGoalSystem(context);
        this.kingdomStrategySystem = new KingdomStrategySystem(context);
        this.contractSystem = new ContractSystem(context);
    }

    public WorldClock getClock() {
        return clock;
    }

    public WorldState getWorld() {
        return world;
    }

    public SimulationContext getContext() {
        return context;
    }

    public ScheduledEventQueue getScheduledEvents() {
        return scheduledEvents;
    }

    public DiplomacySystem getDiplomacySystem() {
        return diplomacySystem;
    }

    public MilitarySystem getMilitarySystem() {
        return militarySystem;
    }

    public world.military.BattleBridge getBattleBridge() {
        return militarySystem.getBattleBridge();
    }

    public WarSystem getWarSystem() {
        return warSystem;
    }

    public SettlementPressureSystem getSettlementPressureSystem() {
        return settlementPressureSystem;
    }

    public PersonGoalSystem getPersonGoalSystem() {
        return personGoalSystem;
    }

    public KingdomStrategySystem getKingdomStrategySystem() {
        return kingdomStrategySystem;
    }

    public ContractSystem getContractSystem() {
        return contractSystem;
    }

    /** Rebuilds derived pressure, personal goals and court plans after generation or load overlays. */
    public void refreshLivingWorldPlans(long minute, boolean publishStrategyChanges) {
        settlementPressureSystem.processWeek(minute, false);
        personGoalSystem.processMonth(minute);
        kingdomStrategySystem.processMonth(minute, publishStrategyChanges);
    }

    public SimulationProfile getProfile() {
        return profile;
    }

    /** Called each render frame to accumulate elapsed real time and advance the world. */
    public void update(double realSeconds) {
        if (clock.isPaused()) return;

        accumulatedWorldMinutes += realSeconds * WorldConfig.WORLD_MINUTES_PER_REAL_SECOND * clock.getSpeed();

        int budget = WorldConfig.MAX_STEPS_PER_FRAME;
        while (accumulatedWorldMinutes >= WorldConfig.STEP_MINUTES && budget-- > 0) {
            advanceMinutes(WorldConfig.STEP_MINUTES);
            accumulatedWorldMinutes -= WorldConfig.STEP_MINUTES;
        }
    }

    /** Advance the clock by the specified minutes and process due events. */
    public void advanceMinutes(long minutes) {
        long profileStart = System.nanoTime();
        long previousMinute = clock.getWorldMinute();
        clock.advance(minutes);
        long current = clock.getWorldMinute();

        // Process scheduled events due at this minute
        for (ScheduledEvent e : scheduledEvents.getDueEvents(current)) {
            onScheduledEvent(e, current);
        }

        long prevHour = previousMinute / WorldConfig.MINUTES_PER_HOUR;
        long currHour = current / WorldConfig.MINUTES_PER_HOUR;
        for (long hour = prevHour + 1; hour <= currHour; hour++) {
            long hourMinute = hour * WorldConfig.MINUTES_PER_HOUR;
            scheduleSystem.processHour(hourMinute);
            tradeSystem.processHour(hourMinute);
            militarySystem.processHour(hourMinute);
        }

        // Process every crossed boundary. This is important for campaign debug
        // controls, loading catch-up, and future fast-forward commands that may
        // advance more than one day at a time.
        long prevDay = previousMinute / WorldConfig.MINUTES_PER_DAY;
        long currDay = current / WorldConfig.MINUTES_PER_DAY;
        for (long day = prevDay + 1; day <= currDay; day++) {
            processDaySystems(day * WorldConfig.MINUTES_PER_DAY);
        }

        long prevMonth = previousMinute / WorldConfig.MINUTES_PER_MONTH;
        long currMonth = current / WorldConfig.MINUTES_PER_MONTH;
        for (long month = prevMonth + 1; month <= currMonth; month++) {
            processMonthSystems(month * WorldConfig.MINUTES_PER_MONTH);
        }

        context.eventHistory.trim(current);
        if (currDay > prevDay) world.indexes.rebuild(world, current);
        profile.recordTick(System.nanoTime() - profileStart);
    }

    /** Prepare systems after a generated or loaded world has populated registries. */
    public void initializeGeneratedWorld() {
        long minute = clock.getWorldMinute();
        settlementPressureSystem.initialize(minute);
        personGoalSystem.processMonth(minute);
        employmentSystem.processWeek(minute);
        tradeSystem.processWeek(minute);
        kingdomStrategySystem.initialize(minute);
        contractSystem.generateInitialOffers(minute);
        scheduleSystem.processHour(minute);
        world.indexes.rebuild(world, minute);
    }

    /** Process all daily systems (production, trade, consumption, market clearing). */
    private void processDaySystems(long currentMinute) {
        productionSystem.processDay(world.geography.getSettlements(), world.people, world.households);
        employmentSystem.processDay();
        householdTradeSystem.processDay();
        householdConsumptionSystem.processDay(currentMinute);
        tradeSystem.processDay(currentMinute);
        militarySystem.processDay(currentMinute);
        warSystem.processDay(currentMinute);
        world.indexes.rebuild(world, currentMinute);
        crimeSystem.processDay(currentMinute);
        long day = currentMinute / WorldConfig.MINUTES_PER_DAY;
        if (day % 7 == 0) {
            employmentSystem.processWeek(currentMinute);
            tradeSystem.processWeek(currentMinute);
            settlementPressureSystem.processWeek(currentMinute);
            contractSystem.processDeadlines(world.player, currentMinute);
            contractSystem.generateDynamicOffers(currentMinute);
        }

        // Clear markets at end of day using current inventories and accounts
        java.util.Map<Long, Inventory> inventories = new java.util.HashMap<>();
        java.util.Map<Long, MoneyAccount> accounts = new java.util.HashMap<>();
        for (world.geography.Settlement s : world.geography.getSettlements().values()) {
            inventories.put(s.id, s.publicStockpile);
            accounts.put(s.id, s.treasury);
        }
        marketSystem.clearMarket(currentMinute, inventories, accounts);
    }

    /** Process all monthly systems (taxes, famine, demographics). */
    private void processMonthSystems(long currentMinute) {
        militarySystem.processMonth(currentMinute);
        taxSystem.processMonth(world.geography.getSettlements(), world.households, world.people, currentMinute);
        famineSystem.processMonth(currentMinute);
        demographicSystem.processMonth();
        settlementPressureSystem.processMonth(currentMinute);
        personGoalSystem.processMonth(currentMinute);
        politicsSystem.processMonth(currentMinute);
        diplomacySystem.processMonth(currentMinute);
        kingdomStrategySystem.processMonth(currentMinute);
        warSystem.processMonth(currentMinute);
    }

    private void onScheduledEvent(ScheduledEvent event, long currentMinute) {
        switch (event.type) {
            case "DEFAULT":
                break;
            case "AMBITION_RIVAL_CLAIMANT":
                handleAmbitionRivalClaimant(currentMinute);
                break;
            case "AMBITION_LOST_HEIR":
                handleAmbitionLostHeir(currentMinute);
                break;
            case "AMBITION_ANCIENT_THREAT":
                handleAmbitionAncientThreat(currentMinute);
                break;
            case "AMBITION_MONTHLY_OPPORTUNITY":
                handleAmbitionMonthlyOpportunity(currentMinute, event.detail);
                break;
            default:
                break;
        }
    }

    /** Rival claimant appears when player gains a title. */
    private void handleAmbitionRivalClaimant(long minute) {
        if (world.player == null || world.player.kingdomRole == PlayerCampaignState.KingdomRole.NONE) return;
        if (world.player.titleIds.isEmpty()) return; // Only if player has a title

        // Find a suitable realm with a crown
        Realm targetRealm = null;
        for (Realm r : world.realms.values()) {
            if (r.rulerTitleId != 0 && r.rulerPersonId != null) {
                Person ruler = world.people.get(r.rulerPersonId);
                if (ruler != null && ruler.alive) {
                    targetRealm = r;
                    break;
                }
            }
        }
        if (targetRealm == null) return;

        // Create a claimant
        long claimantId = world.idGenerator.next();
        Person claimant = new Person(claimantId, "Lord", "Rival", Person.Sex.MALE,
                -30L * WorldConfig.MINUTES_PER_YEAR);
        claimant.currentSettlementId = targetRealm.capitalSettlementId != null ? targetRealm.capitalSettlementId : targetRealm.rulerPersonId;
        claimant.homeSettlementId = claimant.currentSettlementId;
        claimant.type = Person.PersonType.NOBLE;
        claimant.opinionOfPlayer = -80;
        claimant.rememberLifeEvent("Declared a rival claim to the throne", minute);
        world.people.put(claimantId, claimant);

        // Create claim on the crown
        Title crown = world.titles.get(targetRealm.rulerTitleId);
        if (crown != null) {
            Claim claim = new Claim(world.idGenerator.next(),
                    claimantId, crown.id, 75.0,
                    Claim.ClaimSource.DISPUTED_SUCCESSION, minute);
            world.claims.put(claim.id, claim);
            crown.claimIds.add(claim.id);
        }

        context.eventBus.publish(new WorldEvent(world.idGenerator.next(), minute,
                "RIVAL_CLAIMANT_APPEARED",
                claimant.givenName + " " + claimant.familyName + " presses a claim on " + targetRealm.name + "'s throne!"));
    }

    /** Lost heir event when player becomes a ruler. */
    private void handleAmbitionLostHeir(long minute) {
        if (world.player == null) return;
        boolean isRuler = false;
        for (Realm r : world.realms.values()) {
            if (r.rulerPersonId != null && r.rulerPersonId == world.player.personId) {
                isRuler = true;
                break;
            }
        }
        if (!isRuler) return;

        context.eventBus.publish(new WorldEvent(world.idGenerator.next(), minute,
                "LOST_HEIR_RUMOR",
                "Rumors spread of a lost heir to a fallen dynasty. Finding them could secure a powerful alliance."));
    }

    /** Ancient threat awakens when player forms an empire. */
    private void handleAmbitionAncientThreat(long minute) {
        if (world.player == null) return;
        int realmCount = 0;
        for (Realm r : world.realms.values()) {
            if (r.rulerPersonId != null && r.rulerPersonId == world.player.personId) realmCount++;
        }
        if (realmCount < 2) return; // Only for emperors

        context.eventBus.publish(new WorldEvent(world.idGenerator.next(), minute,
                "ANCIENT_THREAT_AWAKENS",
                "From the wastes beyond the map, an ancient power stirs. The great realms must unite or fall."));
    }

    /** Monthly opportunity events. */
    private void handleAmbitionMonthlyOpportunity(long minute, String detail) {
        if (world.player == null) return;
        int monthNum = Integer.parseInt(detail);

        String[] opportunities = {
            "A wealthy merchant offers a lucrative trade contract.",
            "A band of mercenaries seeks a new commander.",
            "A scholar claims to have found a map to a lost ruin.",
            "A minor noble requests aid against a usurper.",
            "A religious pilgrimage passes through your lands.",
            "A dragon has been sighted in the northern mountains.",
            "A plague breaks out in a neighboring realm.",
            "A comet streaks across the sky — omens abound.",
            "A master smith offers to forge a legendary weapon.",
            "A spy network operates in your territory.",
            "A magical anomaly appears in the capital.",
            "The harvest festival brings unexpected guests."
        };

        String msg = opportunities[(monthNum - 1) % opportunities.length];
        context.eventBus.publish(new WorldEvent(world.idGenerator.next(), minute,
                "MONTHLY_OPPORTUNITY", msg));
    }

    /** Publish an event to all subscribers. */
    public void publish(WorldEvent event) {
        context.eventBus.publish(event);
    }
}
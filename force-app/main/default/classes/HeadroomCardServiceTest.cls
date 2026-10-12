/**
 * HeadroomCardServiceTest — verifies the Headroom Position Card payload is a faithful,
 * non-diverging projection of the governed HeadroomAggregate that AmaizeAnalyzeHeadroom
 * already computes: same figures as the text answer / headroomJson, correct no-data vs
 * zero-vs-positive-vs-negative distinctions, next-available-year and data-quality-note
 * threading, and null-safety. Read-only except where fixtures require Allocation records.
 */
@isTest
private class HeadroomCardServiceTest {

    @TestSetup
    static void setup() {
        Budget_Scenario__c s = HeadroomTestData.makeCurrentScenario();
        // Same Core Program Kenya fixture as AmaizeAnalyzeHeadroomTest: two lines that sum to
        // Budget 1.5M, Secured 0.4M, Secured Headroom 1.1M, Headroom Available.
        HeadroomTestData.makeLine(s.Id, 'Kenya', 'Core Program - KE', 'N/A', 'Extension', 'N/A', 'N/A',
            -1000000, 300000, 100000, 100000);
        HeadroomTestData.makeLine(s.Id, 'Kenya', 'Core Program - KE', 'N/A', 'Field Operations', 'N/A', 'N/A',
            -500000, 100000, 0, 0);
    }

    private static Id scenarioId() {
        return [SELECT Id FROM Budget_Scenario__c WHERE Is_Current_Scenario__c = true LIMIT 1].Id;
    }

    private static AmaizeAnalyzeHeadroom.Request req(String program, String country, Integer fy) {
        AmaizeAnalyzeHeadroom.Request r = new AmaizeAnalyzeHeadroom.Request();
        r.program = program; r.country = country; r.fiscalYear = fy;
        return r;
    }

    private static AmaizeAnalyzeHeadroom.Result run(AmaizeAnalyzeHeadroom.Request r) {
        return AmaizeAnalyzeHeadroom.analyze(new List<AmaizeAnalyzeHeadroom.Request>{ r })[0];
    }

    // §4/§30: the card and the governed headroomJson text channel must never disagree — both are
    // pure projections of the SAME HeadroomAggregate computed once per request.
    @isTest
    static void foundCardMatchesGovernedFiguresAndHeadroomJson() {
        AmaizeAnalyzeHeadroom.Result res = run(req('Core Program', 'Kenya', 2027));

        System.assertEquals(true, res.found);
        System.assertEquals(true, res.card.found);
        System.assertEquals('FOUND', res.card.state);
        System.assertEquals('Kenya', res.card.country);
        System.assertEquals('2027', res.card.year);
        System.assertEquals(1500000, res.card.budget);
        System.assertEquals(400000, res.card.securedFunding);
        System.assertEquals(1100000, res.card.securedHeadroom);
        System.assertEquals(2, res.card.budgetLinesIncluded);
        System.assertEquals('Headroom Available', res.card.headroomStatus);
        System.assertEquals(res.signal, res.card.headroomStatus);
        System.assertEquals(null, res.card.message);
        // Cross-check against the existing headroomJson channel (already asserted in
        // AmaizeAnalyzeHeadroomTest) so both outputs are provably the same computation.
        System.assert(res.headroomJson.contains('"budgetAmount":1500000'), res.headroomJson);
        System.assert(res.headroomJson.contains('"securedFunding":400000'), res.headroomJson);
        System.assert(res.headroomJson.contains('"securedHeadroom":1100000'), res.headroomJson);
    }

    // §5/§25: a governed zero category (Unrestricted) is a real, displayable position — zero
    // figures with status "Not Applicable" — not a no-data state.
    @isTest
    static void zeroCategoryCardIsDisplayableWithZeroFigures() {
        AmaizeAnalyzeHeadroom.Result res = run(req('Unrestricted', 'Kenya', 2027));

        System.assertEquals(true, res.card.found);
        System.assertEquals('ZERO', res.card.state);
        System.assertEquals('Not Applicable', res.card.headroomStatus);
        System.assertEquals(0, res.card.budget);
        System.assertEquals(0, res.card.securedHeadroom);
        System.assertEquals(null, res.card.message);
    }

    // §25/§26: an unconfigured category is a no-data state with the SAME governed explanation
    // as the text answer, never a fabricated $0 position.
    @isTest
    static void notConfiguredCardIsNoDataWithGovernedMessage() {
        AmaizeAnalyzeHeadroom.Result res = run(req('Miscellaneous', 'Kenya', 2027));

        System.assertEquals(false, res.card.found);
        System.assertEquals('NOT_CONFIGURED', res.card.state);
        System.assertEquals(res.summary, res.card.message);
        System.assertEquals(0, res.card.budgetLinesIncluded);
    }

    // §25: no qualifying Budget Lines is NOT $0 Headroom — the card must say so, not show zeros.
    @isTest
    static void noQualifyingLinesCardIsNoDataNotZero() {
        AmaizeAnalyzeHeadroom.Result res = run(req('Systems Change', 'Kenya', 2027));   // none seeded

        System.assertEquals(false, res.found);
        System.assertEquals(false, res.card.found);
        System.assertEquals('NONE', res.card.state);
        System.assertEquals(res.summary, res.card.message);
    }

    // §5: negative Headroom must render as the true negative figure (Overfunded), never as
    // available capacity.
    @isTest
    static void overfundedCardShowsTrueNegativeForecastHeadroom() {
        HeadroomTestData.makeLineForYear(scenarioId(), '2027', 'Rwanda', 'Farm Input Sales - RW', 'N/A', 'Trees',
            'N/A', 'N/A', -500000, 1000000, 0, 0);   // budget 500K, forecast funding 1M -> overfunded by 500K

        AmaizeAnalyzeHeadroom.Result res = run(req('Trees', 'Rwanda', 2027));

        System.assertEquals(true, res.card.found);
        System.assertEquals(-500000, res.card.forecastHeadroom);
    }

    // §19: the next-available-year lookahead flows into the card, verbatim from HeadroomService.
    @isTest
    static void nextAvailableYearFlowsIntoCard() {
        Id sId = scenarioId();
        HeadroomTestData.makeLineForYear(sId, '2027', 'Rwanda', 'Farm Input Sales - RW', 'N/A', 'Trees',
            'N/A', 'N/A', -500000, 500000, 0, 0);    // HR 0 — fully funded 2027
        HeadroomTestData.makeLineForYear(sId, '2028', 'Rwanda', 'Farm Input Sales - RW', 'N/A', 'Trees',
            'N/A', 'N/A', -800000, 100000, 0, 0);    // HR +700K — available 2028

        AmaizeAnalyzeHeadroom.Result res = run(req('Trees', 'Rwanda', 2027));

        System.assertEquals(true, res.card.found);
        System.assertEquals(0, res.card.forecastHeadroom);
        System.assertEquals('2028', res.card.nextAvailableYear);
        System.assertEquals(700000, res.card.nextAvailableHeadroom);
    }

    // §26: reuses the SAME reconciliation as the text answer (AmaizeAnalyzeHeadroom.potentialOpps)
    // — the card must not independently decide the stored rollup is understated.
    @isTest
    static void dataQualityNoteSurfacesUnderstatedPotentialFunding() {
        Budget_Line__c line = HeadroomTestData.makeLine(scenarioId(), 'Uganda', 'Farm Input Sales - UG', 'N/A',
            'Trees', 'N/A', 'N/A', -500000, 100000, 0, 0);   // stored likely/pipeline = 0
        HeadroomTestData.makeOppAllocations('Likely', new List<Id>{ line.Id }, 200000, 'Uganda',
            'Farm Input Sales - UG');

        AmaizeAnalyzeHeadroom.Result res = run(req('Trees', 'Uganda', 2027));

        System.assertNotEquals(null, res.card.dataQualityNote);
        System.assert(res.card.dataQualityNote.contains(AmaizeFormat.money(200000, null)), res.card.dataQualityNote);
    }

    // §20/§26: two distinct potential Opportunities pluralize the note correctly (still the SAME
    // reconciliation as the text answer — not an independently-decided card wording).
    @isTest
    static void dataQualityNoteSurfacesMultiplePotentialOpportunities() {
        Id sId = scenarioId();
        Budget_Line__c line = HeadroomTestData.makeLine(sId, 'Kenya', 'Farm Input Sales - KE', 'N/A',
            'Market Access', 'N/A', 'N/A', -900000, 100000, 0, 0);   // stored likely/pipeline = 0
        HeadroomTestData.makeOppAllocations('Likely', new List<Id>{ line.Id }, 150000, 'Kenya', 'Farm Input Sales - KE');
        HeadroomTestData.makeOppAllocations('Pipeline', new List<Id>{ line.Id }, 90000, 'Kenya', 'Farm Input Sales - KE');

        AmaizeAnalyzeHeadroom.Result res = run(req('Market Access', 'Kenya', 2027));

        System.assertNotEquals(null, res.card.dataQualityNote);
        System.assert(res.card.dataQualityNote.contains('2 potential Opportunities'), res.card.dataQualityNote);
    }

    // §10: Dimension Mode resolves and populates the card identically to Program Mode — the
    // card doesn't care how the population was resolved.
    @isTest
    static void dimensionModeCardUsesDimensionValueAsProgram() {
        HeadroomTestData.makeLine(scenarioId(), 'Kenya', 'Core Program - KE', 'Field Operations Costs',
            'Extension', 'Staff Costs', 'Crop Insurance', -1000000, 0, 0, 0);

        AmaizeAnalyzeHeadroom.Request r = new AmaizeAnalyzeHeadroom.Request();
        r.country = 'Kenya'; r.fiscalYear = 2027; r.dimensionValue = 'Crop Insurance';
        AmaizeAnalyzeHeadroom.Result res = run(r);

        System.assertEquals(true, res.card.found);
        System.assertEquals('Crop Insurance', res.card.program);
        System.assertEquals(1000000, res.card.forecastHeadroom);
    }

    // Null-safety / no-DML unit coverage directly on the service.
    @isTest
    static void buildCardHandlesNullAggregateAndNeedsInfoWithoutDml() {
        System.assertEquals(false, HeadroomCardService.buildCard(null, null, null, null).found);

        HeadroomAggregate a = new HeadroomAggregate();
        a.state = HeadroomAggregate.State.NEEDS_INFO;
        a.missing.add('country');
        HeadroomCardPayload c = HeadroomCardService.buildCard(a, null, null, 'I still need the country.');

        System.assertEquals(false, c.found);
        System.assertEquals('NEEDS_INFO', c.state);
        System.assertEquals('I still need the country.', c.message);
        System.assertEquals(0, c.budget);
    }

    @isTest
    static void toJsonSerializesGovernedFields() {
        HeadroomAggregate a = new HeadroomAggregate();
        a.state = HeadroomAggregate.State.FOUND;
        a.country = 'Kenya'; a.category = 'Trees'; a.fiscalYear = '2028';
        a.budgetAmount = 100; a.securedFunding = 40; a.securedHeadroom = 60; a.forecastHeadroom = 60;
        a.headroomStatus = 'Some Headroom Available'; a.budgetLinesIncluded = 1;

        String json = HeadroomCardService.toJson(HeadroomCardService.buildCard(a, null, null, null));

        System.assert(json.contains('"found":true'), json);
        System.assert(json.contains('"country":"Kenya"'), json);
        System.assert(json.contains('"securedHeadroom":60'), json);
    }
}

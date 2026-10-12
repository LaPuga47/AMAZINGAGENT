/**
 * HeadroomCardPayload — the deterministic, presentation-only data shape for the Headroom
 * Position Card (a Custom Lightning Type rendered by the headroomPositionCard LWC).
 *
 * Every field is a direct, unmodified projection of HeadroomAggregate (see
 * HeadroomCardService.buildCard) — no figure here is calculated, rounded, or reinterpreted
 * by this class or by the LWC that renders it.
 *
 * Fields carry BOTH @InvocableVariable (so Agent Builder's action-output introspector
 * recurses into this nested Apex-defined type at all — a top-level @InvocableVariable field
 * whose members are only @AuraEnabled is not surfaced as an agent output) and @AuraEnabled
 * (so the platform can derive this class's Custom Lightning Type schema from it; schema.json
 * references "@apexClassType/c__HeadroomCardPayload"). @JsonAccess makes the class visible to
 * that cross-boundary introspection/serialization.
 */
@JsonAccess(serializable='always' deserializable='always')
public with sharing class HeadroomCardPayload {

    // True for FOUND and governed-ZERO states (a real, displayable position). False for
    // NONE / NOT_CONFIGURED / NEEDS_INFO / AMBIGUOUS / NOT_FOUND — the card then renders a
    // neutral no-data state using `state` and `message`, never a fabricated $0 position.
    @InvocableVariable @AuraEnabled public Boolean found = false;

    // Mirrors HeadroomAggregate.State — lets the card distinguish exactly why there is no
    // financial position without guessing (No Data vs Not Configured vs Needs Info, etc.).
    @InvocableVariable @AuraEnabled public String state;

    // Present only when found = false: the same governed explanation the text answer gives.
    @InvocableVariable @AuraEnabled public String message;

    @InvocableVariable @AuraEnabled public String country;
    // resolved Headroom category, or the dimension value in Dimension Mode
    @InvocableVariable @AuraEnabled public String program;
    @InvocableVariable @AuraEnabled public String year;
    @InvocableVariable @AuraEnabled public String currencyIsoCode;

    // The eight governed financial fields — verbatim from HeadroomAggregate, never recomputed.
    @InvocableVariable @AuraEnabled public Decimal budget = 0;
    @InvocableVariable @AuraEnabled public Decimal securedFunding = 0;
    @InvocableVariable @AuraEnabled public Decimal likelyFunding = 0;
    @InvocableVariable @AuraEnabled public Decimal pipelineFunding = 0;
    @InvocableVariable @AuraEnabled public Decimal forecastFunding = 0;
    @InvocableVariable @AuraEnabled public Decimal securedHeadroom = 0;
    @InvocableVariable @AuraEnabled public Decimal forecastHeadroom = 0;
    @InvocableVariable @AuraEnabled public String headroomStatus;

    @InvocableVariable @AuraEnabled public Integer budgetLinesIncluded = 0;

    // Optional: populated only when the governed reconciliation (see
    // AmaizeAnalyzeHeadroom.potentialOpps) finds qualifying Likely/Pipeline Allocations the
    // stored Budget Line rollup understates. Null otherwise — never fabricated.
    @InvocableVariable @AuraEnabled public String dataQualityNote;

    // Optional: populated only when HeadroomService.findNextAvailableYear found a future year
    // with Forecast Headroom > 0. Both null together when no such year was found/searched.
    @InvocableVariable @AuraEnabled public String nextAvailableYear;
    @InvocableVariable @AuraEnabled public Decimal nextAvailableHeadroom;
}
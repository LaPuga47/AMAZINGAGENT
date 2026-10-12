/**
 * HeadroomCardService — builds the Headroom Position Card payload from the SAME governed
 * HeadroomAggregate the text answer (AmaizeAnalyzeHeadroom) already computed. No figure is
 * calculated here: every value is copied verbatim from an object HeadroomService already
 * produced, so the card and the conversational/detail answer can never disagree.
 *
 * dataQualityNote reuses AmaizeAnalyzeHeadroom.potentialOpps — the existing, tested
 * reconciliation that finds qualifying Likely/Pipeline Allocations a stale Budget Line
 * rollup understates — rather than re-detecting the discrepancy independently.
 */
public with sharing class HeadroomCardService {

    // A displayable position exists only for FOUND (aggregated lines) and ZERO (governed zero
    // category). Every other state is a no-data condition — never presented as $0.
    private static final Set<HeadroomAggregate.State> DISPLAYABLE = new Set<HeadroomAggregate.State>{
        HeadroomAggregate.State.FOUND, HeadroomAggregate.State.ZERO
    };

    /**
     * @param a         the governed aggregate this response is already built from (required)
     * @param nextYear  the next-available-year lookahead, when one was run (FOUND only; else null)
     * @param potential the Competing Grants reconciliation, when one was run (FOUND only; else null)
     * @param message   the governed no-data explanation already produced for this outcome
     *                  (AmaizeAnalyzeHeadroom's own summary text) — used only when not displayable
     */
    public static HeadroomCardPayload buildCard(HeadroomAggregate a, HeadroomService.NextAvailableYear nextYear,
            CompetingGrantsResult potential, String message) {
        HeadroomCardPayload c = new HeadroomCardPayload();
        if (a == null) {
            return c;
        }

        c.state = (a.state == null) ? null : a.state.name();
        c.found = DISPLAYABLE.contains(a.state);
        c.country = a.country;
        c.program = a.category;
        c.year = a.fiscalYear;
        c.currencyIsoCode = a.currencyIsoCode;
        c.budgetLinesIncluded = a.budgetLinesIncluded;
        c.headroomStatus = a.headroomStatus;

        if (c.found) {
            c.budget = a.budgetAmount;
            c.securedFunding = a.securedFunding;
            c.likelyFunding = a.likelyFunding;
            c.pipelineFunding = a.pipelineFunding;
            c.forecastFunding = a.forecastFunding;
            c.securedHeadroom = a.securedHeadroom;
            c.forecastHeadroom = a.forecastHeadroom;
        } else {
            c.message = message;
        }

        if (nextYear != null && nextYear.found) {
            c.nextAvailableYear = nextYear.year;
            c.nextAvailableHeadroom = nextYear.availableHeadroom;
        }

        if (potential != null) {
            List<CompetingGrant> understated = AmaizeAnalyzeHeadroom.potentialOpps(a, potential);
            if (understated != null && !understated.isEmpty()) {
                Decimal potentialAmt = AmaizeBudgetHeadroom.nz(potential.combinedCompeting);
                String amountText = AmaizeFormat.money(potentialAmt, a.currencyIsoCode);
                c.dataQualityNote = understated.size() == 1
                    ? 'Stored Likely/Pipeline funding may understate the funding position — a potential '
                        + 'Opportunity of approximately ' + amountText + ' was found for this population.'
                    : 'Stored Likely/Pipeline funding may understate the funding position — ' + understated.size()
                        + ' potential Opportunities totaling approximately ' + amountText
                        + ' were found for this population.';
            }
        }

        return c;
    }

    /** Machine-readable form of the card payload, for tests and any future JSON-based consumer. */
    public static String toJson(HeadroomCardPayload card) {
        return JSON.serialize(card);
    }
}
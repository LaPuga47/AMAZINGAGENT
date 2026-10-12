/**
 * HeadroomCardRenderer — the only reason this class exists is that Flow has no built-in way
 * to serialize an Apex-defined object to JSON. It performs no calculation: it takes the
 * already-computed HeadroomCardPayload (built by HeadroomCardService.buildCard from the
 * governed HeadroomAggregate) and calls the existing HeadroomCardService.toJson on it,
 * wrapping the result in the transport-only HeadroomPositionCardData for the
 * Headroom_Position_Card_Render Flow's output boundary.
 *
 * Request wraps HeadroomCardPayload in its own single field (rather than taking
 * List<HeadroomCardPayload> directly) so Flow exposes exactly one input parameter ("card")
 * instead of flattening HeadroomCardPayload's own ~19 fields into individual inputs.
 */
public with sharing class HeadroomCardRenderer {

    public class Request {
        @InvocableVariable(
            label='Card'
            description='The already-computed Headroom Position Card payload to serialize.'
            required=true)
        public HeadroomCardPayload card;
    }

    public class Result {
        @InvocableVariable(label='Options' description='Transport wrapper carrying the deterministic Headroom Position Card JSON.')
        public HeadroomPositionCardData options;
    }

    @InvocableMethod(
        label='Render Headroom Position Card'
        description='Serializes an already-computed Headroom Position Card payload into the deterministic JSON transport wrapper used by the Flow-backed Agentforce action. Presentation-only — performs no calculation.')
    public static List<Result> render(List<Request> requests) {
        List<Result> results = new List<Result>();
        for (Request req : requests) {
            Result r = new Result();
            r.options = new HeadroomPositionCardData(HeadroomCardService.toJson(req.card));
            results.add(r);
        }
        return results;
    }
}
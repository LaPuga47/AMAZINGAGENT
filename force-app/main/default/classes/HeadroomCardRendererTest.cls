/**
 * HeadroomCardRendererTest — confirms the render action is a pure serialization pass-through:
 * the JSON it produces matches HeadroomCardService.toJson on the identical payload, verbatim.
 * No financial figure is computed anywhere in this class or its test.
 */
@isTest
private class HeadroomCardRendererTest {

    private static HeadroomCardRenderer.Request req(HeadroomCardPayload card) {
        HeadroomCardRenderer.Request r = new HeadroomCardRenderer.Request();
        r.card = card;
        return r;
    }

    @isTest
    static void renderProducesTheSameJsonAsHeadroomCardService() {
        HeadroomCardPayload card = new HeadroomCardPayload();
        card.found = true;
        card.state = 'FOUND';
        card.country = 'Kenya';
        card.program = 'Trees';
        card.year = '2028';
        card.headroomStatus = 'Headroom Available';
        card.securedHeadroom = 1100000;
        card.forecastHeadroom = 500000;

        List<HeadroomCardRenderer.Result> results =
            HeadroomCardRenderer.render(new List<HeadroomCardRenderer.Request>{ req(card) });

        System.assertEquals(1, results.size());
        String expectedJson = HeadroomCardService.toJson(card);
        System.assertEquals(expectedJson, results[0].options.headroomPositionCardJSON);
        System.assert(results[0].options.headroomPositionCardJSON.contains('"securedHeadroom":1100000'),
            results[0].options.headroomPositionCardJSON);
    }

    @isTest
    static void renderHandlesMultipleCardsInOneCall() {
        HeadroomCardPayload a = new HeadroomCardPayload();
        a.found = false; a.state = 'NONE'; a.message = 'No qualifying Budget Line records were found.';
        HeadroomCardPayload b = new HeadroomCardPayload();
        b.found = true; b.state = 'ZERO'; b.headroomStatus = 'Not Applicable';

        List<HeadroomCardRenderer.Result> results =
            HeadroomCardRenderer.render(new List<HeadroomCardRenderer.Request>{ req(a), req(b) });

        System.assertEquals(2, results.size());
        System.assert(results[0].options.headroomPositionCardJSON.contains('"found":false'));
        System.assert(results[1].options.headroomPositionCardJSON.contains('"found":true'));
    }
}

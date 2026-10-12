/**
 * HeadroomPositionCardDataTest — the wrapper is a pure transport shape; these tests only
 * confirm its constructors behave (no financial logic exists here to test).
 */
@isTest
private class HeadroomPositionCardDataTest {

    @isTest
    static void defaultConstructorStartsBlank() {
        HeadroomPositionCardData d = new HeadroomPositionCardData();
        System.assertEquals('', d.headroomPositionCardJSON);
    }

    @isTest
    static void jsonConstructorCarriesTheGivenValueVerbatim() {
        String json = '{"found":true,"country":"Kenya"}';
        HeadroomPositionCardData d = new HeadroomPositionCardData(json);
        System.assertEquals(json, d.headroomPositionCardJSON);
    }

    @isTest
    static void jsonConstructorTreatsNullAsBlank() {
        HeadroomPositionCardData d = new HeadroomPositionCardData(null);
        System.assertEquals('', d.headroomPositionCardJSON);
    }
}

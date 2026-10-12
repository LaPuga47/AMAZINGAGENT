Map<String, Object> inputs = new Map<String, Object>{
    'country' => 'Kenya',
    'program' => 'Trees',
    'fiscalYear' => 2028
};
Flow.Interview.Headroom_Position_Card_Render interview =
    new Flow.Interview.Headroom_Position_Card_Render(inputs);
interview.start();
Object options = interview.getVariableValue('Options');
System.debug('OPTIONS_RESULT>>> ' + options);
if (options instanceof HeadroomPositionCardData) {
    HeadroomPositionCardData data = (HeadroomPositionCardData) options;
    System.debug('CARD_JSON>>> ' + data.headroomPositionCardJSON);
}

/**
 * HeadroomPositionCardData — thin transport wrapper carrying the deterministic Headroom
 * Position Card JSON (see HeadroomCardService.toJson) across the Headroom_Position_Card_Render
 * Flow's output boundary to the headroomPositionCard Custom Lightning Type.
 *
 * Contains no financial logic, no SOQL, no aggregation, no calculation — the JSON it carries
 * is produced entirely by HeadroomCardService.buildCard/toJson from the existing governed
 * HeadroomAggregate. This class only exists to give Flow an Apex-defined output shape.
 */
@JsonAccess(serializable='always' deserializable='always')
public with sharing class HeadroomPositionCardData {

    @AuraEnabled
    public String headroomPositionCardJSON;

    public HeadroomPositionCardData() {
        this.headroomPositionCardJSON = '';
    }

    public HeadroomPositionCardData(String jsonValue) {
        this.headroomPositionCardJSON = jsonValue == null ? '' : jsonValue;
    }
}
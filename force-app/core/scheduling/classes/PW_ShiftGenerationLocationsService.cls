/**
 * The Locations part of the Shift Generation service: the places staff pick from when they set up a
 * program or close a place for a day (ShiftGeneration.listLocations). Runs in user mode through
 * PW_ShiftGenerationLocationsSelector, so a user who may not read locations sees none.
 */
public with sharing class PW_ShiftGenerationLocationsService implements PW_IShiftGenerationLocationsService {
    /**
     * Locations for staff to pick from, active ones first and then by name. Inactive locations stay
     * in the list, marked, so an old program or shift still shows its place.
     * @param chapterId only this chapter's locations; blank lists every chapter's
     * @return one entry per location: its Id, name, and whether it is active
     */
    public List<PW_LocationSummaryDto> listLocations(Id chapterId) {
        List<PW_LocationSummaryDto> answer = new List<PW_LocationSummaryDto>();
        if (!Schema.SObjectType.PW_Location__c.isAccessible()) {
            return answer;
        }
        for (PW_Location__c place : new PW_ShiftGenerationLocationsSelector().selectForPicking(chapterId)) {
            PW_LocationSummaryDto dto = new PW_LocationSummaryDto();
            dto.locationId = place.Id;
            dto.name = place.Name;
            dto.active = place.PW_Active__c == true;
            answer.add(dto);
        }
        return answer;
    }
}

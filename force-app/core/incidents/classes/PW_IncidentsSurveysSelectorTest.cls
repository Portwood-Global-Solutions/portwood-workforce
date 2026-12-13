/**
 * Tests for the satisfaction report (card INC-002): averages per program and per lead, small
 * groups hidden, comments without names when asked, the refusals, and user mode.
 */
@IsTest(
    testFor='ApexClass:PW_IncidentsSurveysSelector, ApexClass:PW_IncidentsSurveysScores, ApexClass:PW_IncidentsSurveysService'
)
private class PW_IncidentsSurveysSelectorTest {
    @IsTest
    static void averagesPerProgramHideSmallGroups() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            PW_Program__c foodBank = PW_TestDataFactoryPrograms.program().put('Name', 'Food Bank').insertOne();
            PW_Program__c tutoring = PW_TestDataFactoryPrograms.program().put('Name', 'Tutoring').insertOne();
            Contact ava = PW_TestDataFactory.contact().insertOne();
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Integer index = 0; index < 12; index++) {
                rows.add(answer(foodBank.Id, index < 6 ? 5 : 4, Datetime.now().addMinutes(-index)));
            }
            rows[0].put(PW_Survey_Response__c.PW_Comments__c, 'Loved it');
            rows[0].put(PW_Survey_Response__c.PW_Anonymous__c, true);
            rows[0].put(PW_Survey_Response__c.PW_Contact__c, ava.Id);
            rows[1].put(PW_Survey_Response__c.PW_Comments__c, 'Well run');
            rows[1].put(PW_Survey_Response__c.PW_Contact__c, ava.Id);
            for (Integer index = 0; index < 3; index++) {
                rows.add(answer(tutoring.Id, 2, Datetime.now()));
            }
            rows[12].put(PW_Survey_Response__c.PW_Comments__c, 'Too few to show');
            rows.add(answer(tutoring.Id, 1, Datetime.now().addDays(-40)));
            PW_TestDataFactoryEngagement.surveyResponse().insertRows(rows);
            PW_IncidentsSurveysScores.settings = new PW_Settings__mdt(PW_Small_Group_Threshold__c = 10);
            List<PW_SatisfactionRowDto> found;
            System.runAs(PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.COORDINATOR)) {
                Integer queries = Limits.getQueries();
                found = service().getSatisfaction(query('Program', null));
                Assert.isTrue(Limits.getQueries() - queries <= 3, 'Within 3 SOQL');
            }
            Assert.areEqual(2, found.size(), 'Food Bank and Tutoring: ' + JSON.serialize(found));
            Assert.areEqual('Food Bank', found[0].groupName, 'Sorted by name');
            Assert.areEqual(12, found[0].responses, 'Twelve answers this month');
            Assert.areEqual(4.5, found[0].averageRating, 'Averaging 4.5');
            Assert.isFalse(found[0].suppressed, 'Big enough to show');
            Assert.areEqual(2, found[0].comments.size(), 'Both comments');
            Assert.areEqual('Loved it', found[0].comments[0].comment, 'Newest first');
            Assert.isNull(found[0].comments[0].volunteerName, 'Ava asked to stay anonymous');
            Assert.areEqual(nameOf(ava.Id), found[0].comments[1].volunteerName, 'Named when not anonymous');
            Assert.areEqual(Date.today(), found[0].comments[1].servedOn, 'Dated when answered');
            Assert.areEqual('Tutoring', found[1].groupName, 'Then Tutoring');
            Assert.areEqual(3, found[1].responses, 'Three answers this month');
            Assert.isTrue(found[1].suppressed, 'Too few to show');
            Assert.isNull(found[1].averageRating, 'No average for a small group');
            Assert.isTrue(found[1].comments.isEmpty(), 'No comments for a small group');
        }
    }

    @IsTest
    static void averagesPerLeadCountOnlyTheChosenPrograms() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            PW_Program__c foodBank = PW_TestDataFactoryPrograms.program().insertOne();
            PW_Program__c tutoring = PW_TestDataFactoryPrograms.program().insertOne();
            List<Contact> leads = PW_TestDataFactory.contact().insertMany(2);
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            List<Integer> ratings = new List<Integer>{ 3, 4, 5, 1 };
            for (Integer index = 0; index < 4; index++) {
                Map<SObjectField, Object> row = answer(
                    index < 3 ? foodBank.Id : tutoring.Id,
                    ratings[index],
                    Datetime.now()
                );
                row.put(PW_Survey_Response__c.PW_Lead_Contact__c, leads[index == 0 ? 0 : 1].Id);
                rows.add(row);
            }
            rows.add(answer(foodBank.Id, 5, Datetime.now()));
            PW_TestDataFactoryEngagement.surveyResponse().insertRows(rows);
            PW_IncidentsSurveysScores.settings = new PW_Settings__mdt(PW_Small_Group_Threshold__c = 1);
            List<PW_SatisfactionRowDto> found;
            System.runAs(PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.COORDINATOR)) {
                found = service().getSatisfaction(query('Lead', new List<Id>{ foodBank.Id }));
            }
            Map<String, PW_SatisfactionRowDto> byName = new Map<String, PW_SatisfactionRowDto>();
            for (PW_SatisfactionRowDto row : found) {
                byName.put(row.groupName, row);
            }
            Assert.areEqual(2, found.size(), 'One row per lead, none for answers without a lead');
            Assert.areEqual(3.0, byName.get(nameOf(leads[0].Id)).averageRating, 'The first lead has one 3');
            Assert.areEqual(2, byName.get(nameOf(leads[1].Id)).responses, 'Tutoring answers do not count');
            Assert.areEqual(4.5, byName.get(nameOf(leads[1].Id)).averageRating, 'A 4 and a 5');
        }
    }

    @IsTest
    static void aReportNeedsARangeAndAGrouping() {
        PW_SatisfactionQueryDto noRange = query('Program', null);
        noRange.range = null;
        PW_SatisfactionQueryDto backwards = query('Program', null);
        backwards.range.endDate = backwards.range.startDate.addDays(-1);
        List<String> keys = new List<String>();
        System.runAs(PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.COORDINATOR)) {
            for (
                PW_SatisfactionQueryDto bad : new List<PW_SatisfactionQueryDto>{
                    null,
                    noRange,
                    query(null, null),
                    query('Weather', null),
                    backwards
                }
            ) {
                keys.add(refusal(bad));
            }
        }
        Assert.areEqual(5, keys.size(), 'Every case tried');
        Assert.areEqual(
            new Set<String>{ PW_Exception.LABEL_VALIDATION },
            new Set<String>(keys),
            'Each is a validation error'
        );
    }

    @IsTest
    static void someoneWithoutPortwoodAccessSeesNoScores() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            PW_Program__c foodBank = PW_TestDataFactoryPrograms.program().insertOne();
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Integer index = 0; index < 12; index++) {
                rows.add(answer(foodBank.Id, 5, Datetime.now()));
            }
            PW_TestDataFactoryEngagement.surveyResponse().insertRows(rows);
            String key;
            System.runAs(PW_IncidentsSafetyTestSupport.staff(null)) {
                key = refusal(query('Program', null));
            }
            Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, key, 'Una cannot read survey answers');
        }
    }

    private static PW_IIncidentsSurveysService service() {
        return PW_IncidentsServices.surveys();
    }

    private static Map<SObjectField, Object> answer(Id programId, Integer rating, Datetime submitted) {
        return new Map<SObjectField, Object>{
            PW_Survey_Response__c.PW_Program__c => programId,
            PW_Survey_Response__c.PW_Rating__c => rating,
            PW_Survey_Response__c.PW_Submitted_On__c => submitted
        };
    }

    /**
     * A satisfaction query for the last 30 days.
     * @param groupBy Program or Lead
     * @param programIds the programs to count, or null for all
     * @return the query
     */
    private static PW_SatisfactionQueryDto query(String groupBy, List<Id> programIds) {
        PW_SatisfactionQueryDto dto = new PW_SatisfactionQueryDto();
        dto.range = new PW_DateRangeDto();
        dto.range.startDate = Date.today().addDays(-30);
        dto.range.endDate = Date.today();
        dto.groupBy = groupBy;
        dto.programIds = programIds;
        return dto;
    }

    private static String nameOf(Id contactId) {
        return [SELECT Name FROM Contact WHERE Id = :contactId WITH SYSTEM_MODE LIMIT 1].Name;
    }

    private static String refusal(PW_SatisfactionQueryDto query) {
        try {
            return 'answered ' + service().getSatisfaction(query).size();
        } catch (PW_Exception e) {
            return e.getLabelKey();
        }
    }
}

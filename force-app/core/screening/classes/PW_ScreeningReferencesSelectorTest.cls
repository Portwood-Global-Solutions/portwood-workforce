/**
 * Tests for PW_ScreeningReferencesSelector: people come with their newest open Reference step, and
 * every read runs in user mode.
 */
@IsTest(testFor='ApexClass:PW_ScreeningReferencesSelector')
private class PW_ScreeningReferencesSelectorTest {
    private static PW_Screening_Step__c step(Id planId, String stepType) {
        return PW_TestDataFactoryScreening.screeningStep()
            .withScreeningPlan(planId)
            .put('Name', stepType + ' step')
            .put('PW_Step_Type__c', stepType)
            .insertOne();
    }

    private static Id progress(Id contactId, Id stepId, String status) {
        return PW_TestDataFactoryScreening.volunteerScreening()
            .withContact(contactId)
            .withScreeningStep(stepId)
            .withStatus(status)
            .insertOne()
            .Id;
    }

    @IsTest
    static void peopleComeWithTheirNewestOpenReferenceStep() {
        User coordinator = PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Coordinator' }
        );
        System.runAs(coordinator) {
            List<Contact> people = PW_TestDataFactory.createContacts(3);
            Id planId = PW_TestDataFactoryScreening.screeningPlan().insertOne().Id;
            Id references = step(planId, PW_ScreeningReferencesSelector.REFERENCE_STEP).Id;
            Id interview = step(planId, 'Interview').Id;
            Id anasReferences = progress(people[0].Id, references, 'In Progress');
            progress(people[0].Id, interview, 'Not Started');
            progress(people[1].Id, references, 'Passed');

            Map<Id, Contact> found = new PW_ScreeningReferencesSelector()
                .peopleWithReferenceSteps(new Set<Id>{ people[0].Id, people[1].Id, people[2].Id, planId });

            Assert.areEqual(3, found.size(), 'Only people, and every person asked about');
            Assert.areEqual(1, found.get(people[0].Id).PW_Screening_Progress__r.size(), 'Only the Reference step');
            Assert.areEqual(anasReferences, found.get(people[0].Id).PW_Screening_Progress__r[0].Id, 'Her open one');
            Assert.isTrue(found.get(people[1].Id).PW_Screening_Progress__r.isEmpty(), 'A passed step is not open');
            Assert.isTrue(found.get(people[2].Id).PW_Screening_Progress__r.isEmpty(), 'No plan, no step');
            Assert.isNotNull(found.get(people[2].Id).Name, 'The name comes too');
        }
    }

    @IsTest
    static void aUserWithoutAccessReadsNothing() {
        Contact ana = PW_TestDataFactory.createContacts(1)[0];
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            Boolean refused = false;
            try {
                new PW_ScreeningReferencesSelector().peopleWithReferenceSteps(new Set<Id>{ ana.Id });
            } catch (QueryException error) {
                refused = true;
            }
            Assert.isTrue(refused, 'User mode refuses a caller who cannot read screening steps');
        }
    }
}

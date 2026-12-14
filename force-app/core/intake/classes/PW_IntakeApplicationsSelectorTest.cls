/**
 * Tests for PW_IntakeApplicationsSelector: reads run in user mode, so a user sees only what the
 * org lets them see, and every filter narrows the rows.
 */
@IsTest(testFor='ApexClass:PW_IntakeApplicationsSelector')
private class PW_IntakeApplicationsSelectorTest {
    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    @IsTest
    static void readsOnlyWhatTheUserMaySee() {
        PW_Intake_Form__c form = PW_TestDataFactoryIntake.intakeForm().put('PW_Url_Slug__c', 'apply-here').insertOne();
        Contact hidden = PW_TestDataFactory.contact().withEmail('hidden@example.org').insertOne();
        PW_IntakeApplicationsSelector selector = new PW_IntakeApplicationsSelector();
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
            Boolean refused = false;
            try {
                selector.formBySlug('apply-here');
            } catch (System.QueryException error) {
                refused = true;
            } catch (System.SecurityException error) {
                refused = true;
            }
            Assert.isTrue(refused, 'No Intake Form access, no read');
        }
        System.runAs(coordinator()) {
            Assert.areEqual(form.Id, selector.formBySlug('apply-here').Id, 'The form by its address');
            Assert.isNull(selector.formBySlug('nowhere'), 'No form at that address');
            Assert.isNull(selector.contactById(hidden.Id), 'A Contact the user cannot see');
            Assert.isTrue(
                selector.candidatesFor(new List<Contact>{ new Contact(Email = 'hidden@example.org') }).isEmpty(),
                'Matching sees only visible Contacts'
            );
            Assert.isTrue(
                selector.candidatesFor(new List<Contact>{ new Contact() }).isEmpty(),
                'Blank values match nothing'
            );
        }
    }

    @IsTest
    static void filtersTheQueueAndThePlans() {
        PW_Intake_Form__c form = PW_TestDataFactoryIntake.intakeForm().insertOne();
        PW_Program__c program = PW_TestDataFactoryPrograms.program().insertOne();
        PW_Chapter__c chapter = PW_TestDataFactoryPrograms.chapter().insertOne();
        PW_Screening_Plan__c active = PW_TestDataFactoryScreening.screeningPlan()
            .put('PW_Program__c', program.Id)
            .put('PW_Active__c', true)
            .insertOne();
        PW_TestDataFactoryScreening.screeningPlan()
            .put('PW_Program__c', program.Id)
            .put('PW_Active__c', false)
            .insertOne();
        PW_IntakeApplicationsSelector selector = new PW_IntakeApplicationsSelector();
        System.runAs(coordinator()) {
            Contact person = PW_TestDataFactory.contact().insertOne();
            PW_Application__c inChapter = PW_TestDataFactoryIntake.application()
                .withContact(person.Id)
                .withIntakeForm(form.Id)
                .put('PW_Chapter__c', chapter.Id)
                .insertOne();
            PW_TestDataFactoryIntake.application().withContact(person.Id).withIntakeForm(form.Id).insertOne();
            PW_ReviewQueueFilterDto filter = new PW_ReviewQueueFilterDto();
            filter.chapterId = chapter.Id;
            List<PW_Application__c> rows = selector.queue(new Set<String>{ 'Submitted' }, filter);
            Assert.areEqual(1, rows.size(), 'Only the chapter');
            Assert.areEqual(inChapter.Id, rows[0].Id, 'The chapter application');
            Assert.areEqual(2, selector.queue(new Set<String>{ 'Submitted' }, null).size(), 'No filter');
            Assert.isTrue(selector.queue(new Set<String>{ 'Approved' }, null).isEmpty(), 'By status');
            Assert.areEqual(1, selector.forDecision(new Set<Id>{ inChapter.Id, form.Id }).size(), 'Only applications');
            Assert.isTrue(selector.latestFiles(new Set<Id>()).isEmpty(), 'No files');
            List<PW_Screening_Plan__c> plans = selector.programPlans(new Set<Id>{ program.Id });
            Assert.areEqual(1, plans.size(), 'Only the active program plan');
            Assert.areEqual(active.Id, plans[0].Id, 'The active plan');
        }
    }
}

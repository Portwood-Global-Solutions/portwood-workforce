@IsTest(
    testFor='ApexClass:PW_GroupsRequirementsService, ApexClass:PW_GroupsRequirementsViews, ApexClass:PW_GroupsRequirementsRules, ApexClass:PW_GroupsRequirementsLetters'
)
private class PW_GroupsRequirementsServiceTest {
    private static final PW_GroupsRequirementsService SERVICE = new PW_GroupsRequirementsService();
    private static final String VALIDATION = PW_Exception.LABEL_VALIDATION;
    private static final String NOT_AUTHORIZED = PW_Exception.LABEL_NOT_AUTHORIZED;
    private static final String FAKE_PROVIDER = 'PW_GroupsRequirementsServiceTest.FakeProvider';

    /**
     * A document provider that answers the letter action with a tiny PDF.
     */
    public class FakeProvider implements System.Callable {
        /**
         * Answers the letter action.
         * @param action the action name
         * @param args the letter details
         * @return the PDF
         */
        public Object call(String action, Map<String, Object> args) {
            return Blob.valueOf('%PDF-1.4 ' + action + ' ' + args.get('contactName'));
        }
    }

    // A coordinator user, or with no access names a user with no object access, like a portal request.
    private static User userWith(List<String> accessNames) {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', accessNames);
    }

    private static User coordinator() {
        return userWith(new List<String>{ 'PW_Coordinator' });
    }

    private static Contact person(String firstName, String lastName) {
        return PW_TestDataFactory.contact().put('FirstName', firstName).put('LastName', lastName).insertMany(1)[0];
    }

    // A requirement with no due date, unless the test sets one with dueIn.
    private static PW_Service_Requirement__c requirement(Id contactId, String kind, Decimal target) {
        return PW_TestDataFactoryScheduling.serviceRequirement()
            .withContact(contactId)
            .put('PW_Requirement_Type__c', kind)
            .put('PW_Target_Hours__c', target)
            .insertOne();
    }

    // A 40 hour requirement due some days from today.
    private static PW_Service_Requirement__c dueIn(Id contactId, Integer days) {
        return PW_TestDataFactoryScheduling.serviceRequirement()
            .withContact(contactId)
            .put('PW_Target_Hours__c', 40)
            .put('PW_Due_Date__c', Date.today().addDays(days))
            .insertOne();
    }

    private static void hours(PW_Service_Requirement__c target, Decimal amount, String status) {
        PW_TestDataFactoryScheduling.timeEntry()
            .withContact(target.PW_Contact__c)
            .put('PW_Service_Requirement__c', target.Id)
            .put('PW_Hours__c', amount)
            .put('PW_Status__c', status)
            .insertMany(1);
    }

    private static PW_Identity signedIn(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    private static PW_ServiceRequirementDraftDto draft(Id contactId, String kind, Decimal target) {
        PW_ServiceRequirementDraftDto draft = new PW_ServiceRequirementDraftDto();
        draft.contactId = contactId;
        draft.kind = kind;
        draft.targetHours = target;
        draft.dueDate = Date.today().addDays(60);
        return draft;
    }

    // Runs one operation and answers the label key it was refused with, or null when it worked.
    private static String refusal(String operation, Object first, Object second) {
        try {
            switch on operation {
                when 'save' {
                    SERVICE.saveServiceRequirement((PW_ServiceRequirementDraftDto) first);
                }
                when 'list' {
                    SERVICE.listServiceRequirements((List<Id>) first);
                }
                when 'listMine' {
                    SERVICE.listMyServiceRequirements((PW_Identity) first);
                }
                when else {
                    SERVICE.requestVerificationLetter((PW_Identity) first, (Id) second);
                }
            }
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void saveTracksHoursAgainstATarget() {
        System.runAs(coordinator()) {
            Contact jordan = person('Jordan', 'Lee');
            PW_ServiceRequirementDraftDto school = draft(jordan.Id, 'School', 40);
            school.supervisorName = 'Ms. Grant';
            school.supervisorEmail = 'grant@school.example.org';

            Test.startTest();
            PW_ServiceRequirementViewDto view = SERVICE.saveServiceRequirement(school);
            Assert.isTrue(Limits.getQueries() <= 3, 'saveServiceRequirement should stay within 3 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 1, 'saveServiceRequirement should stay within 1 DML statement');
            Test.stopTest();

            PW_Service_Requirement__c saved = [
                SELECT PW_Requirement_Type__c, PW_Target_Hours__c, PW_Due_Date__c, PW_Supervisor_Name__c, PW_Status__c
                FROM PW_Service_Requirement__c
                WHERE Id = :view.requirementId
            ];
            Assert.areEqual('School', saved.PW_Requirement_Type__c, 'The type should be saved');
            Assert.areEqual(40, saved.PW_Target_Hours__c, 'The target should be saved');
            Assert.areEqual(Date.today().addDays(60), saved.PW_Due_Date__c, 'The due date should be saved');
            Assert.areEqual('Ms. Grant', saved.PW_Supervisor_Name__c, 'The supervisor should be saved');
            Assert.areEqual('Active', saved.PW_Status__c, 'A new requirement is Active');
            Assert.areEqual('Jordan Lee', view.contactName, 'The answer names Jordan');
            Assert.areEqual(0, view.hoursDone, 'No hours are done yet');
            Assert.areEqual('On Track', view.pace, 'A new requirement is on track');
            Assert.isFalse(view.letterReady, 'No letter is ready yet');
            Assert.isNull(view.letter, 'There is no letter');
        }
    }

    @IsTest
    static void saveChangesARequirementAndKeepsItsHours() {
        System.runAs(coordinator()) {
            Contact jordan = person('Jordan', 'Lee');
            PW_Service_Requirement__c school = requirement(jordan.Id, 'School', 40);
            hours(school, 12, 'Approved');
            PW_ServiceRequirementDraftDto change = draft(jordan.Id, 'Scholarship', 30);
            change.requirementId = school.Id;

            PW_ServiceRequirementViewDto view = SERVICE.saveServiceRequirement(change);

            Assert.areEqual('Scholarship', view.kind, 'The type should change');
            Assert.areEqual(12, view.hoursDone, 'The hours stay');
            Assert.areEqual(1, [SELECT COUNT() FROM PW_Service_Requirement__c], 'No second requirement is made');
        }
    }

    @IsTest
    static void saveRefusesABadDraft() {
        System.runAs(coordinator()) {
            Contact jordan = person('Jordan', 'Lee');
            Contact sam = person('Sam', 'Patel');
            PW_ServiceRequirementDraftDto badEmail = draft(jordan.Id, 'School', 40);
            badEmail.supervisorEmail = 'grant at school';
            PW_ServiceRequirementDraftDto moved = draft(sam.Id, 'School', 40);
            moved.requirementId = requirement(jordan.Id, 'School', 40).Id;
            PW_ServiceRequirementDraftDto unseen = draft(jordan.Id, 'School', 40);
            unseen.requirementId =
                PW_Service_Requirement__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
                '000000000009';
            List<PW_ServiceRequirementDraftDto> cases = new List<PW_ServiceRequirementDraftDto>{
                null,
                draft(jordan.Id, 'Court Ordered', 0),
                draft(jordan.Id, 'Probation', 40),
                draft(null, 'School', 40),
                badEmail,
                moved,
                unseen
            };
            for (PW_ServiceRequirementDraftDto bad : cases) {
                Assert.areEqual(VALIDATION, refusal('save', bad, null), 'A bad draft should be refused: ' + bad);
            }
            Assert.areEqual(1, [SELECT COUNT() FROM PW_Service_Requirement__c], 'No requirement should be made');
        }
    }

    @IsTest
    static void saveRunsInUserMode() {
        Contact jordan = person('Jordan', 'Lee');
        Boolean refused = false;
        System.runAs(userWith(new List<String>())) {
            try {
                SERVICE.saveServiceRequirement(draft(jordan.Id, 'School', 40));
            } catch (Exception error) {
                refused = true;
            }
        }
        Assert.isTrue(refused, 'A user with no Portwood access should not save a requirement');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Service_Requirement__c], 'No requirement should be made');
    }

    @IsTest
    static void listCountsApprovedHoursAndPace() {
        System.runAs(coordinator()) {
            Contact jordan = person('Jordan', 'Lee');
            Contact sam = person('Sam', 'Patel');
            Contact ana = person('Ana', 'Ruiz');
            PW_Service_Requirement__c school = dueIn(jordan.Id, 30);
            PW_Service_Requirement__c court = dueIn(sam.Id, 30);
            requirement(ana.Id, 'Scholarship', 20);
            Test.setCreatedDate(school.Id, Datetime.now().addDays(-30));
            Test.setCreatedDate(court.Id, Datetime.now().addDays(-30));
            hours(school, 10, 'Approved');
            hours(school, 15, 'Approved');
            hours(school, 5, 'Pending');
            hours(court, 10, 'Approved');

            Map<Id, PW_ServiceRequirementViewDto> byContact = new Map<Id, PW_ServiceRequirementViewDto>();
            for (
                PW_ServiceRequirementViewDto view : SERVICE.listServiceRequirements(
                    new List<Id>{ jordan.Id, sam.Id, ana.Id }
                )
            ) {
                byContact.put(view.contactId, view);
            }

            Assert.areEqual(25, byContact.get(jordan.Id).hoursDone, 'Only Approved hours count');
            Assert.areEqual('On Track', byContact.get(jordan.Id).pace, '25 is at least 40 times 30 / 60');
            Assert.areEqual('Behind', byContact.get(sam.Id).pace, '10 is less than 20');
            Assert.areEqual('On Track', byContact.get(ana.Id).pace, 'No due date is on track');
            Assert.areEqual(0, byContact.get(ana.Id).hoursDone, 'Ana has no hours');
        }
    }

    @IsTest
    static void listRefusesMoreThan200People() {
        List<Id> people = new List<Id>();
        for (Contact volunteer : PW_TestDataFactory.createContacts(201)) {
            people.add(volunteer.Id);
        }
        System.runAs(coordinator()) {
            Assert.areEqual('PW_Error_Too_Many', refusal('list', people, null), 'More than 200 people is too many');
            Assert.areEqual(VALIDATION, refusal('list', null, null), 'A list is required');
        }
    }

    @IsTest
    static void listTakes200PeopleInOneCall() {
        System.runAs(coordinator()) {
            List<Contact> volunteers = PW_TestDataFactory.createContacts(200);
            List<Map<SObjectField, Object>> requirementRows = new List<Map<SObjectField, Object>>();
            // Every fourth person in turn: met (target 10), overdue, closed, and active.
            List<String> savedStatuses = new List<String>{ 'Active', 'Active', 'Closed', 'Active' };
            List<Date> dueDates = new List<Date>{ null, Date.today().addDays(-1), null, null };
            for (Integer i = 0; i < volunteers.size(); i++) {
                Integer turn = Math.mod(i, 4);
                requirementRows.add(
                    new Map<SObjectField, Object>{
                        PW_Service_Requirement__c.PW_Contact__c => volunteers[i].Id,
                        PW_Service_Requirement__c.PW_Target_Hours__c => turn == 0 ? 10 : 40,
                        PW_Service_Requirement__c.PW_Status__c => savedStatuses[turn],
                        PW_Service_Requirement__c.PW_Due_Date__c => dueDates[turn]
                    }
                );
            }
            List<Map<SObjectField, Object>> entryRows = new List<Map<SObjectField, Object>>();
            for (
                PW_Service_Requirement__c target : PW_TestDataFactoryScheduling.serviceRequirement()
                    .insertRows(requirementRows)
            ) {
                Map<SObjectField, Object> row = new Map<SObjectField, Object>{
                    PW_Time_Entry__c.PW_Contact__c => target.PW_Contact__c,
                    PW_Time_Entry__c.PW_Service_Requirement__c => target.Id,
                    PW_Time_Entry__c.PW_Hours__c => 5,
                    PW_Time_Entry__c.PW_Status__c => 'Approved'
                };
                entryRows.add(row);
                entryRows.add(row.clone());
            }
            PW_TestDataFactoryScheduling.timeEntry().insertRows(entryRows);
            List<Id> people = new List<Id>(new Map<Id, Contact>(volunteers).keySet());

            Test.startTest();
            List<PW_ServiceRequirementViewDto> views = SERVICE.listServiceRequirements(people);
            Assert.isTrue(Limits.getQueries() <= 3, 'listServiceRequirements should stay within 3 SOQL queries');
            Assert.areEqual(0, Limits.getDmlStatements(), 'listServiceRequirements should not write');
            Assert.isTrue(Limits.getCpuTime() <= 1000, 'listServiceRequirements should stay within 1000 ms of CPU');
            Test.stopTest();

            Assert.areEqual(200, views.size(), 'The answer should list 200 rows');
            Map<String, Integer> byStatus = new Map<String, Integer>();
            for (PW_ServiceRequirementViewDto view : views) {
                Assert.areEqual(10, view.hoursDone, 'Each row has 10 hours');
                byStatus.put(view.status, (byStatus.containsKey(view.status) ? byStatus.get(view.status) : 0) + 1);
            }
            for (String status : new List<String>{ 'Met', 'Overdue', 'Closed', 'Active' }) {
                Assert.areEqual(50, byStatus.get(status), 'Each status is worked out for 50 people: ' + status);
            }
        }
    }

    @IsTest
    static void listMineShowsOnlyTheVolunteersOwn() {
        Contact jordan = person('Jordan', 'Lee');
        Contact sam = person('Sam', 'Patel');
        PW_Service_Requirement__c school = requirement(jordan.Id, 'School', 40);
        hours(school, 30, 'Approved');
        requirement(sam.Id, 'Court Ordered', 20);
        List<PW_ServiceRequirementViewDto> mine;
        System.runAs(userWith(new List<String>())) {
            Test.startTest();
            mine = SERVICE.listMyServiceRequirements(signedIn(jordan.Id));
            Assert.isTrue(Limits.getQueries() <= 3, 'listMyServiceRequirements should stay within 3 SOQL queries');
            Assert.areEqual(0, Limits.getDmlStatements(), 'listMyServiceRequirements should not write');
            Test.stopTest();
            Assert.areEqual(NOT_AUTHORIZED, refusal('listMine', null, null), 'No identity should be refused');
        }
        Assert.areEqual(1, mine.size(), 'Only Jordan\'s requirement is listed');
        Assert.areEqual('School', mine[0].kind, 'It is the school requirement');
        Assert.areEqual(30, mine[0].hoursDone, 'Jordan has 30 hours');
        Assert.isNull(mine[0].letter, 'Portal answers carry no file link');
    }

    @IsTest
    static void letterIsMadeOnceTheHoursAreMet() {
        Contact jordan = person('Jordan', 'Lee');
        PW_Service_Requirement__c school = requirement(jordan.Id, 'School', 40);
        hours(school, 40, 'Approved');
        PW_GroupsRequirementsLetters.providerOverride = FAKE_PROVIDER;
        PW_LetterResultDto first;
        PW_LetterResultDto again;
        System.runAs(userWith(new List<String>())) {
            Test.startTest();
            first = SERVICE.requestVerificationLetter(signedIn(jordan.Id), school.Id);
            Assert.isTrue(Limits.getQueries() <= 5, 'requestVerificationLetter should stay within 5 SOQL queries');
            Assert.isTrue(
                Limits.getDmlStatements() <= 2,
                'requestVerificationLetter should stay within 2 DML statements'
            );
            Test.stopTest();
            again = SERVICE.requestVerificationLetter(signedIn(jordan.Id), school.Id);
        }
        PW_Service_Requirement__c saved = [
            SELECT PW_Letter_File_Id__c, PW_Status__c
            FROM PW_Service_Requirement__c
            WHERE Id = :school.Id
        ];
        Assert.areEqual('Met', saved.PW_Status__c, 'The requirement is Met');
        Assert.isNotNull(saved.PW_Letter_File_Id__c, 'The requirement keeps the file');
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM ContentDocumentLink WHERE LinkedEntityId = :school.Id],
            'Asking again makes no new file'
        );
        Assert.areEqual('Met', first.requirement.status, 'The answer is Met');
        Assert.isTrue(first.requirement.letterReady, 'The letter is ready');
        Assert.isNull(first.requirement.letter, 'The portal answer carries no link');
        Assert.isTrue(first.letter.fileName.endsWith('.pdf'), 'The letter is a PDF file');
        Assert.areEqual('application/pdf', first.letter.mimeType, 'The letter is a PDF');
        Assert.areEqual(first.letter.contentBase64, again.letter.contentBase64, 'Asking again returns the same letter');

        System.runAs(coordinator()) {
            Assert.isTrue(SERVICE.listServiceRequirements(new List<Id>{ jordan.Id }).size() == 1, 'Staff can list it');
        }
    }

    @IsTest
    static void letterIsRefusedUntilItCanBeMade() {
        Contact jordan = person('Jordan', 'Lee');
        PW_Service_Requirement__c partial = requirement(jordan.Id, 'School', 40);
        hours(partial, 30, 'Approved');
        hours(partial, 10, 'Pending');
        PW_Service_Requirement__c met = requirement(jordan.Id, 'Scholarship', 10);
        hours(met, 10, 'Approved');
        PW_Service_Requirement__c samsMet = requirement(person('Sam', 'Patel').Id, 'Court Ordered', 20);
        hours(samsMet, 20, 'Approved');
        Id gone =
            PW_Service_Requirement__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
            '000000000009';
        PW_Identity identity = signedIn(jordan.Id);
        System.runAs(userWith(new List<String>())) {
            PW_GroupsRequirementsLetters.providerOverride = FAKE_PROVIDER;
            Assert.areEqual(
                'PW_Error_Grp_No_Letter_Yet',
                refusal('letter', identity, partial.Id),
                'Pending hours do not count'
            );
            Assert.areEqual(
                'PW_Error_Not_Found',
                refusal('letter', identity, samsMet.Id),
                'Sam\'s requirement looks the same as a missing one'
            );
            Assert.areEqual(
                'PW_Error_Not_Found',
                refusal('letter', identity, gone),
                'A removed requirement is not found'
            );
            Assert.areEqual(
                'PW_Error_Not_Found',
                refusal('letter', identity, jordan.Id),
                'A Contact Id is not a requirement'
            );
            Assert.areEqual(NOT_AUTHORIZED, refusal('letter', null, met.Id), 'No identity should be refused');
            PW_GroupsRequirementsLetters.providerOverride = '';
            Assert.areEqual(
                'PW_Error_Rec_No_Document_Provider',
                refusal('letter', identity, met.Id),
                'Letters are off with no provider'
            );
            PW_GroupsRequirementsLetters.providerOverride = 'PW_GroupsRequirementsViews';
            Assert.areEqual(
                'PW_Error_Rec_No_Document_Provider',
                refusal('letter', identity, met.Id),
                'A class that cannot make letters is no provider'
            );
        }
        List<Id> asked = new List<Id>{ partial.Id, met.Id, samsMet.Id };
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM ContentDocumentLink WHERE LinkedEntityId IN :asked],
            'No file should be made'
        );
    }

    @IsTest
    static void someoneElsesRequirementLooksTheSameAsAMissingOne() {
        Contact jordan = person('Jordan', 'Lee');
        PW_Service_Requirement__c samsMet = requirement(person('Sam', 'Patel').Id, 'Court Ordered', 20);
        hours(samsMet, 20, 'Approved');
        PW_Service_Requirement__c removed = requirement(jordan.Id, 'School', 10);
        Id removedId = removed.Id;
        delete removed;
        PW_Identity identity = signedIn(jordan.Id);
        List<PW_Exception> errors = new List<PW_Exception>();
        List<Integer> queries = new List<Integer>();
        System.runAs(userWith(new List<String>())) {
            PW_GroupsRequirementsLetters.providerOverride = FAKE_PROVIDER;
            for (Id asked : new List<Id>{ samsMet.Id, removedId }) {
                Integer before = Limits.getQueries();
                try {
                    SERVICE.requestVerificationLetter(identity, asked);
                } catch (PW_Exception error) {
                    errors.add(error);
                }
                queries.add(Limits.getQueries() - before);
            }
        }
        Assert.areEqual(2, errors.size(), 'Both are refused');
        Assert.areEqual('PW_Error_Not_Found', errors[0].getLabelKey(), 'Someone else\'s requirement is Not Found');
        Assert.areEqual(errors[1].getLabelKey(), errors[0].getLabelKey(), 'The same label and status');
        Assert.areEqual(errors[1].getMessage(), errors[0].getMessage(), 'The same message');
        Assert.areEqual(errors[1].getUserMessage(), errors[0].getUserMessage(), 'The same words for the volunteer');
        Assert.areEqual(queries[1], queries[0], 'The same number of queries');
        Assert.areEqual(0, [SELECT COUNT() FROM ContentVersion], 'No ContentVersion is made');
    }

    @IsTest
    static void paceCountsTheShareOfTimeUsed() {
        PW_ServiceRequirementViewDto view = new PW_ServiceRequirementViewDto();
        view.targetHours = 40;
        view.hoursDone = 20;
        view.dueDate = Date.newInstance(2026, 3, 1);
        System.runAs(userWith(new List<String>())) {
            Assert.isTrue(
                PW_GroupsRequirementsViews.onTrack(view, Date.newInstance(2026, 1, 1), Date.newInstance(2026, 1, 30)),
                'Half the hours by halfway is on track'
            );
            Assert.isFalse(
                PW_GroupsRequirementsViews.onTrack(view, Date.newInstance(2026, 1, 1), Date.newInstance(2026, 4, 1)),
                'Half the hours after the due date is behind'
            );
            Id fileId =
                ContentVersion.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000009';
            PW_FileLinkDto link = PW_GroupsRequirementsViews.fileLink(
                (ContentVersion) JSON.deserialize(
                    JSON.serialize(
                        new Map<String, Object>{ 'Id' => fileId, 'Title' => 'Letter', 'FileExtension' => 'pdf' }
                    ),
                    ContentVersion.class
                )
            );
            Assert.areEqual('Letter.pdf', link.fileName, 'The file name has its extension');
            Assert.isTrue(link.downloadUrl.endsWith(fileId), 'The link downloads the file');
            Assert.areEqual(
                'Letter',
                PW_GroupsRequirementsViews.fileLink(new ContentVersion(Id = fileId, Title = 'Letter')).fileName,
                'No extension, no dot'
            );
            PW_ServiceRequirementViewDto unsaved = PW_GroupsRequirementsViews.view(
                new PW_Service_Requirement__c(
                    PW_Target_Hours__c = 10,
                    PW_Status__c = 'Active',
                    PW_Due_Date__c = Date.today().addDays(5)
                ),
                null,
                null
            );
            Assert.areEqual('On Track', unsaved.pace, 'A requirement made today is on track');
            Assert.areEqual(0, unsaved.hoursDone, 'No hours is zero');
        }
    }
}

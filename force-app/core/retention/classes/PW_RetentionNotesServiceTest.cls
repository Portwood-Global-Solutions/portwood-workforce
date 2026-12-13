/**
 * Tests for PW_RetentionNotesService (RET-002): private staff notes and tags, as a coordinator in
 * user mode, with the refusals and the 200-record bulk cases from the card.
 */
@IsTest(testFor='ApexClass:PW_RetentionNotesService')
private class PW_RetentionNotesServiceTest {
    private static PW_IRetentionNotesService service() {
        return PW_RetentionServices.notes();
    }

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static PW_TagRequestDto tagging(List<Id> recordIds, List<String> tagNames) {
        PW_TagRequestDto request = new PW_TagRequestDto();
        request.recordIds = recordIds;
        request.tagNames = tagNames;
        return request;
    }

    private static Integer linkCount() {
        return [SELECT COUNT() FROM PW_Tag_Link__c WHERE PW_Tag__c != NULL WITH SYSTEM_MODE];
    }

    private static void assertRefused(PW_TagRequestDto request, String labelKey) {
        try {
            service().tagRecords(request);
            Assert.fail('Refused with ' + labelKey);
        } catch (PW_Exception error) {
            Assert.areEqual(labelKey, error.getLabelKey(), 'Refused with the right message');
        }
    }

    @IsTest
    static void aCoordinatorAddsAPrivateNote() {
        User staff = coordinator();
        System.runAs(staff) {
            Contact ana = PW_TestDataFactory.contact().insertOne();
            PW_StaffNoteInputDto input = new PW_StaffNoteInputDto();
            input.contactId = ana.Id;
            input.body = 'Prefers mornings. Ask her about leading the Saturday sort.';
            PW_StaffNoteViewDto view = service().addStaffNote(input);
            PW_Staff_Note__c saved = [SELECT PW_Contact__c, PW_Body__c FROM PW_Staff_Note__c WITH SYSTEM_MODE];
            Assert.areEqual(saved.Id, view.noteId, 'The note Id');
            Assert.areEqual(ana.Id, saved.PW_Contact__c, 'On Ana');
            Assert.areEqual(input.body, saved.PW_Body__c, 'With the text');
            Assert.areEqual(input.body, view.body, 'The answer has the text');
            Assert.areEqual(UserInfo.getName(), view.authorName, 'Written by the coordinator');
            Assert.isNotNull(view.createdAt, 'With the time');
        }
    }

    @IsTest
    static void aBlankNoteOrAMissingPersonIsRefused() {
        System.runAs(coordinator()) {
            Contact ana = PW_TestDataFactory.contact().insertOne();
            Account notAPerson = PW_TestDataFactory.account().insertOne();
            List<PW_StaffNoteInputDto> inputs = new List<PW_StaffNoteInputDto>{ null };
            for (Id contactId : new List<Id>{ ana.Id, null, notAPerson.Id, PW_RestTestSupport.ids(1)[0] }) {
                PW_StaffNoteInputDto input = new PW_StaffNoteInputDto();
                input.contactId = contactId;
                input.body = contactId == ana.Id ? ' ' : 'A note';
                inputs.add(input);
            }
            PW_StaffNoteInputDto tooLong = new PW_StaffNoteInputDto();
            tooLong.contactId = ana.Id;
            tooLong.body = 'x'.repeat(32769);
            inputs.add(tooLong);
            for (PW_StaffNoteInputDto input : inputs) {
                try {
                    service().addStaffNote(input);
                    Assert.fail('Refused');
                } catch (PW_Exception error) {
                    Assert.areEqual('PW_Error_Validation', error.getLabelKey(), 'Refused as a validation error');
                }
            }
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Staff_Note__c WITH SYSTEM_MODE], 'No note is saved');
        }
    }

    @IsTest
    static void aUserWithoutPortwoodAccessAddsNothing() {
        Contact ana = PW_TestDataFactory.contact().insertOne();
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            PW_StaffNoteInputDto input = new PW_StaffNoteInputDto();
            input.contactId = ana.Id;
            input.body = 'Test';
            try {
                service().addStaffNote(input);
                Assert.fail('A user without Portwood access is refused');
            } catch (Exception error) {
                Assert.isNotNull(error.getMessage(), 'Refused');
            }
        }
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Staff_Note__c WITH SYSTEM_MODE], 'No note is saved');
    }

    @IsTest
    static void addingANoteToAPersonWith200NotesStaysInsideItsBudget() {
        System.runAs(coordinator()) {
            Contact ana = PW_TestDataFactory.contact().insertOne();
            PW_TestDataFactoryEngagement.staffNote().withContact(ana.Id).insertMany(200);
            PW_StaffNoteInputDto input = new PW_StaffNoteInputDto();
            input.contactId = ana.Id;
            input.body = 'Note 201';
            Test.startTest();
            service().addStaffNote(input);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();
            Assert.isTrue(queries <= 1, 'At most 1 query, used ' + queries);
            Assert.areEqual(1, statements, 'One DML statement');
            Assert.areEqual(201, [SELECT COUNT() FROM PW_Staff_Note__c WITH SYSTEM_MODE], 'Ana has 201 notes');
        }
    }

    @IsTest
    static void notesListNewestFirstForOnePersonOnly() {
        System.runAs(coordinator()) {
            List<Contact> people = PW_TestDataFactory.createContacts(2);
            List<PW_Staff_Note__c> notes = new List<PW_Staff_Note__c>();
            for (
                String body : new List<String>{
                    'Asked about Spanish shifts.',
                    'Great with new volunteers.',
                    'Called about her new hours.'
                }
            ) {
                notes.add(
                    PW_TestDataFactoryEngagement.staffNote()
                        .withContact(people[0].Id)
                        .put('PW_Body__c', body)
                        .insertOne()
                );
            }
            Test.setCreatedDate(notes[0].Id, Datetime.now().addDays(-10));
            Test.setCreatedDate(notes[1].Id, Datetime.now().addDays(-3));
            PW_TestDataFactoryEngagement.staffNote()
                .withContact(people[1].Id)
                .put('PW_Body__c', 'Ben\'s note')
                .insertOne();

            List<PW_StaffNoteViewDto> views = service().listStaffNotes(people[0].Id);
            Assert.areEqual(3, views.size(), 'Only Ana\'s notes');
            Assert.areEqual('Called about her new hours.', views[0].body, 'Newest first');
            Assert.areEqual('Great with new volunteers.', views[1].body, 'Then 3 days ago');
            Assert.areEqual('Asked about Spanish shifts.', views[2].body, 'Then 10 days ago');
            Assert.isNotNull(views[2].authorName, 'Each has an author');
            Assert.isNotNull(views[2].createdAt, 'Each has a time');
        }
    }

    @IsTest
    static void notesForAMissingPersonAreRefused() {
        System.runAs(coordinator()) {
            for (Id contactId : new List<Id>{ PW_RestTestSupport.ids(1)[0], null }) {
                try {
                    service().listStaffNotes(contactId);
                    Assert.fail('A missing person is refused');
                } catch (PW_Exception error) {
                    Assert.areEqual('PW_Error_Not_Found', error.getLabelKey(), 'Refused as not found');
                }
            }
        }
    }

    @IsTest
    static void tagsGoOnPeopleProgramsRolesAndShiftsAndAreMadeAsNeeded() {
        System.runAs(coordinator()) {
            PW_Tag__c board = PW_TestDataFactoryEngagement.tag().put('Name', 'Board Member').insertOne();
            Contact ana = PW_TestDataFactory.contact().insertOne();
            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().insertOne();
            PW_Role__c role = [SELECT Id, PW_Program__c FROM PW_Role__c WHERE Id = :shift.PW_Role__c WITH SYSTEM_MODE];
            List<Id> recordIds = new List<Id>{ ana.Id, role.PW_Program__c, role.Id, shift.Id };

            Test.startTest();
            List<PW_RecordResultDto> results = service()
                .tagRecords(
                    tagging(recordIds, new List<String>{ ' Spanish  Speaker ', 'board member', 'Spanish Speaker' })
                );
            Test.stopTest();

            Assert.areEqual(4, results.size(), 'One result per record');
            for (PW_RecordResultDto result : results) {
                Assert.isTrue(result.success, 'Tagged ' + result.recordId);
            }
            List<PW_Tag__c> tags = [SELECT Name, PW_Active__c FROM PW_Tag__c WITH SYSTEM_MODE ORDER BY Name];
            Assert.areEqual(2, tags.size(), 'Board Member is reused; Spanish Speaker is made once');
            Assert.areEqual('Spanish Speaker', tags[1].Name, 'Spaces are tidied');
            Assert.isTrue(tags[1].PW_Active__c, 'The new tag is active');
            Assert.areEqual(
                4,
                [SELECT COUNT() FROM PW_Tag_Link__c WHERE PW_Tag__c = :board.Id WITH SYSTEM_MODE],
                'Four links to Board Member'
            );
            Assert.areEqual(8, linkCount(), 'Each record carries both tags');
        }
    }

    @IsTest
    static void taggingARecordAgainMakesNoSecondLink() {
        System.runAs(coordinator()) {
            Contact ana = PW_TestDataFactory.contact().insertOne();
            service().tagRecords(tagging(new List<Id>{ ana.Id }, new List<String>{ 'Spanish Speaker' }));
            List<PW_RecordResultDto> again = service()
                .tagRecords(tagging(new List<Id>{ ana.Id }, new List<String>{ 'Spanish Speaker' }));
            Assert.areEqual(1, again.size(), 'One result');
            Assert.isTrue(again[0].success, 'Still a success');
            Assert.areEqual(1, linkCount(), 'Still one link');
            Assert.isTrue(service().tagRecords(tagging(null, null)).isEmpty(), 'Nothing asked, nothing done');
        }
    }

    @IsTest
    static void badTagRequestsAreRefusedBeforeAnythingIsSaved() {
        System.runAs(coordinator()) {
            Contact ana = PW_TestDataFactory.contact().insertOne();
            Account acme = PW_TestDataFactory.account().insertOne();
            List<Id> anaOnly = new List<Id>{ ana.Id };
            assertRefused(
                tagging(anaOnly, new List<String>{ 'Speaks Spanish and Portuguese and Italian' }),
                'PW_Error_Ret_Tag_Too_Long'
            );
            assertRefused(
                tagging(new List<Id>{ acme.Id }, new List<String>{ 'Spanish Speaker' }),
                'PW_Error_Ret_Untaggable_Record'
            );
            assertRefused(
                tagging(new List<Id>{ ana.Id, null }, new List<String>{ 'Spanish Speaker' }),
                'PW_Error_Ret_Untaggable_Record'
            );
            assertRefused(
                tagging(PW_RestTestSupport.ids(201), new List<String>{ 'Spanish Speaker' }),
                'PW_Error_Too_Many'
            );
            List<String> elevenTags = new List<String>();
            for (Integer index = 0; index < 11; index++) {
                elevenTags.add('Tag ' + index);
            }
            assertRefused(tagging(anaOnly, elevenTags), 'PW_Error_Too_Many');
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Tag__c WITH SYSTEM_MODE], 'No tag is made');
            Assert.areEqual(0, linkCount(), 'No link is made');
        }
    }

    @IsTest
    static void tagging200VolunteersStaysInsideItsBudget() {
        System.runAs(coordinator()) {
            List<Id> recordIds = new List<Id>(new Map<Id, Contact>(PW_TestDataFactory.createContacts(200)).keySet());
            Test.startTest();
            List<PW_RecordResultDto> results = service()
                .tagRecords(tagging(recordIds, new List<String>{ 'Spring Drive', 'Driver' }));
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();
            Assert.areEqual(200, results.size(), 'One result per volunteer');
            Assert.areEqual(400, linkCount(), 'Two links each');
            Assert.isTrue(queries <= 2, 'At most 2 queries, used ' + queries);
            Assert.isTrue(statements <= 2, 'At most 2 DML statements, used ' + statements);
        }
    }

    @IsTest
    static void tagsListWithHowOftenEachIsUsed() {
        System.runAs(coordinator()) {
            List<Contact> people = PW_TestDataFactory.createContacts(5);
            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().insertOne();
            service()
                .tagRecords(
                    tagging(
                        new List<Id>{ people[0].Id, people[1].Id, people[2].Id, shift.Id },
                        new List<String>{ 'Spanish Speaker' }
                    )
                );
            service()
                .tagRecords(tagging(new List<Id>{ people[3].Id, people[4].Id }, new List<String>{ 'Board Member' }));
            PW_TestDataFactoryEngagement.tag().put('Name', 'Unused').insertOne();

            List<PW_TagViewDto> tags = service().listTags();
            Assert.areEqual(3, tags.size(), 'Every tag');
            Assert.areEqual('Spanish Speaker', tags[0].name, 'Most used first');
            Assert.areEqual(4, tags[0].uses, 'Three people and a shift');
            Assert.areEqual(2, tags[1].uses, 'Board Member on two people');
            Assert.areEqual('Unused', tags[2].name, 'The unused tag');
            Assert.areEqual(0, tags[2].uses, 'Used nowhere');
        }
    }
}

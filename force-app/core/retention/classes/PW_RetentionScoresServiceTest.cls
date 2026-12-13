/**
 * Tests for PW_RetentionScoresService (RET-001): at-risk lists, reliability and lapse risk from the
 * settings, the Active and Inactive lifecycle, nudges, and donor flags, with the 200-person bulk
 * case.
 */
@IsTest(testFor='ApexClass:PW_RetentionScoresService, ApexClass:PW_RetentionScoresSelector')
private class PW_RetentionScoresServiceTest {
    private static PW_IRetentionScoresService service() {
        return PW_RetentionServices.scores();
    }

    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    private static Contact person(String first, Map<String, Object> fields) {
        PW_TestDataFactoryPeople.ContactBuilder builder = PW_TestDataFactory.contact().put('FirstName', first);
        for (String field : fields.keySet()) {
            builder.put(field, fields.get(field));
        }
        return builder.insertOne();
    }

    private static Contact reread(Id contactId) {
        return [
            SELECT
                PW_Reliability_Score__c,
                PW_Lapse_Risk__c,
                PW_No_Show_Count__c,
                PW_Last_Shift_Date__c,
                PW_Volunteer_Status__c,
                PW_Is_Donor__c,
                PW_Last_Nudged_On__c
            FROM Contact
            WHERE Id = :contactId
            WITH SYSTEM_MODE
        ];
    }

    // Assignments on past shifts, one per status, the newest first, a week apart.
    private static void history(Id contactId, List<String> statuses, Integer newestDaysAgo) {
        List<Map<Schema.SObjectField, Object>> shiftRows = new List<Map<Schema.SObjectField, Object>>();
        for (Integer index = 0; index < statuses.size(); index++) {
            Datetime starts = Datetime.now().addDays(-(newestDaysAgo + index * 7));
            shiftRows.add(
                new Map<Schema.SObjectField, Object>{
                    PW_Shift__c.PW_Start__c => starts,
                    PW_Shift__c.PW_End__c => starts.addHours(3)
                }
            );
        }
        List<PW_Shift__c> shifts = PW_TestDataFactoryScheduling.shift().insertRows(shiftRows);
        List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
        for (Integer index = 0; index < statuses.size(); index++) {
            rows.add(
                new Map<Schema.SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => shifts[index].Id,
                    PW_Assignment__c.PW_Contact__c => contactId,
                    PW_Assignment__c.PW_Status__c => statuses[index],
                    PW_Assignment__c.PW_Cancelled_On__c => statuses[index] == 'Cancelled'
                        ? shifts[index].PW_Start__c.addHours(-20)
                        : null
                }
            );
        }
        PW_TestDataFactoryScheduling.assignment().insertRows(rows);
    }

    private class FakeSender implements PW_IMessagingSendsService {
        List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();

        /**
         * Records the sends and answers success for each.
         * @param sends the sends
         * @return one success each
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            sent.addAll(sends);
            List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
            for (PW_TemplatedSendDto send : sends) {
                PW_RecordResultDto result = new PW_RecordResultDto();
                result.recordId = send.contactId;
                result.success = true;
                results.add(result);
            }
            return results;
        }

        /**
         * Releases nothing.
         * @param asOf unused
         * @return zero
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }
    }

    @IsTest
    static void atRiskListsHighThenMediumInTheProgramWithASuggestedNudge() {
        System.runAs(admin()) {
            PW_Program__c food = PW_TestDataFactoryPrograms.program().put('Name', 'Food Rescue').insertOne();
            PW_Role__c role = PW_TestDataFactoryPrograms.role().put('PW_Program__c', food.Id).insertOne();
            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().put('PW_Role__c', role.Id).insertOne();
            Contact ana = person(
                'Ana',
                new Map<String, Object>{
                    'PW_Lapse_Risk__c' => 'High',
                    'PW_Reliability_Score__c' => 55,
                    'PW_Last_Shift_Date__c' => Date.today().addDays(-95),
                    'PW_No_Show_Count__c' => 3
                }
            );
            Contact ben = person(
                'Ben',
                new Map<String, Object>{
                    'PW_Lapse_Risk__c' => 'Medium',
                    'PW_Reliability_Score__c' => 80,
                    'PW_Last_Shift_Date__c' => Date.today().addDays(-50)
                }
            );
            Contact cara = person(
                'Cara',
                new Map<String, Object>{ 'PW_Lapse_Risk__c' => 'Low', 'PW_Reliability_Score__c' => 98 }
            );
            person('Dee', new Map<String, Object>{ 'PW_Lapse_Risk__c' => 'High' });
            for (Contact each : new List<Contact>{ ana, ben, cara }) {
                PW_TestDataFactoryScheduling.assignment()
                    .withShift(shift.Id)
                    .withContact(each.Id)
                    .withStatus('Completed')
                    .insertOne();
            }
            PW_RiskFilterDto filter = new PW_RiskFilterDto();
            filter.minimumRisk = 'Medium';
            filter.programIds = new List<Id>{ food.Id };
            filter.limitCount = 50;

            List<PW_VolunteerRiskDto> risks = service().listAtRiskVolunteers(filter);

            Assert.areEqual(2, risks.size(), 'Ana and Ben, not Cara or Dee outside the program');
            Assert.areEqual(ana.Id, risks[0].contactId, 'Ana first');
            Assert.areEqual(55, risks[0].reliabilityScore, 'Her score');
            Assert.areEqual('At Risk', risks[0].reliabilityTier, 'Below 70');
            Assert.areEqual(3, risks[0].noShows, 'Three no-shows');
            Assert.areEqual('PW_We_Miss_You', risks[0].suggestedNudgeKey, 'High risk');
            Assert.areEqual('PW_New_Shifts_Nudge', risks[1].suggestedNudgeKey, 'Medium risk');
            filter.minimumRisk = 'Severe';
            try {
                service().listAtRiskVolunteers(filter);
                Assert.fail('Not a lapse risk');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Validation', error.getLabelKey(), 'Refused');
            }
        }
    }

    @IsTest
    static void scoringFollowsTheSettings() {
        System.runAs(admin()) {
            PW_RetentionScoresService.settingsOverride = new PW_Settings__mdt(
                PW_Lapse_Days__c = 120,
                PW_Cancel_Cutoff_Hours__c = 48,
                PW_Reliability_Window_Days__c = 365
            );
            Contact ana = person('Ana', new Map<String, Object>());
            Contact ben = person('Ben', new Map<String, Object>());
            history(
                ana.Id,
                new List<String>{
                    'Completed',
                    'Completed',
                    'Completed',
                    'Completed',
                    'Completed',
                    'Completed',
                    'Completed',
                    'Completed',
                    'Completed',
                    'Completed'
                },
                7
            );
            history(
                ben.Id,
                new List<String>{ 'Completed', 'No Show', 'No Show', 'No Show', 'Cancelled', 'Completed' },
                130
            );

            Integer scored = service().scoreVolunteers(new List<Id>{ ana.Id, ben.Id });

            Assert.areEqual(2, scored, 'Two people scored');
            Contact anaNow = reread(ana.Id);
            Contact benNow = reread(ben.Id);
            Assert.areEqual(100, anaNow.PW_Reliability_Score__c, 'Always came');
            Assert.areEqual('Low', anaNow.PW_Lapse_Risk__c, 'Came a week ago');
            Assert.areEqual(Date.today().addDays(-7), anaNow.PW_Last_Shift_Date__c, 'Last served a week ago');
            Assert.areEqual(33, benNow.PW_Reliability_Score__c, '2 of 6, with the late cancellation counted');
            Assert.areEqual('High', benNow.PW_Lapse_Risk__c, 'At Risk, and 130 days');
            Assert.areEqual(3, benNow.PW_No_Show_Count__c, 'Three no-shows');

            PW_RetentionScoresService.settingsOverride = new PW_Settings__mdt(
                PW_Lapse_Days__c = 120,
                PW_Cancel_Cutoff_Hours__c = 12,
                PW_Reliability_Window_Days__c = 365
            );
            service().scoreVolunteers(new List<Id>{ ben.Id });
            Assert.areEqual(
                40,
                reread(ben.Id).PW_Reliability_Score__c,
                'A cancellation 20 hours ahead is not late with a 12-hour cutoff'
            );
            Assert.areEqual(0, service().scoreVolunteers(new List<Id>()), 'Nothing to score');
        }
    }

    @IsTest
    static void theLifecycleMovesOnlyActiveAndInactiveVolunteers() {
        System.runAs(admin()) {
            PW_RetentionScoresService.settingsOverride = new PW_Settings__mdt(PW_Lapse_Days__c = 120);
            Contact ana = person(
                'Ana',
                new Map<String, Object>{
                    'PW_Volunteer_Status__c' => 'Active',
                    'PW_Last_Shift_Date__c' => Date.today().addDays(-121)
                }
            );
            Contact ben = person(
                'Ben',
                new Map<String, Object>{
                    'PW_Volunteer_Status__c' => 'Active',
                    'PW_Last_Shift_Date__c' => Date.today().addDays(-30)
                }
            );
            Contact cara = person(
                'Cara',
                new Map<String, Object>{
                    'PW_Volunteer_Status__c' => 'Inactive',
                    'PW_Last_Shift_Date__c' => Date.today().addDays(-2)
                }
            );
            Contact dev = person(
                'Dev',
                new Map<String, Object>{
                    'PW_Volunteer_Status__c' => 'Do Not Place',
                    'PW_Last_Shift_Date__c' => Date.today().addDays(-300)
                }
            );

            PW_LifecycleResultDto result = service().runLifecycle(Date.today());

            Assert.areEqual(1, result.inactivated, 'Ana');
            Assert.areEqual(1, result.reactivated, 'Cara');
            Assert.areEqual('Inactive', reread(ana.Id).PW_Volunteer_Status__c, 'Ana lapsed');
            Assert.areEqual('Active', reread(ben.Id).PW_Volunteer_Status__c, 'Ben stays');
            Assert.areEqual('Active', reread(cara.Id).PW_Volunteer_Status__c, 'Cara is back');
            Assert.areEqual('Do Not Place', reread(dev.Id).PW_Volunteer_Status__c, 'Dev is never touched');
        }
    }

    @IsTest
    static void nudgesGoOnlyToPeopleWhoOptedIn() {
        System.runAs(admin()) {
            FakeSender sender = new FakeSender();
            PW_ServiceRegistry.setOverride('PW_MessagingSendsService', sender);
            Contact ana = person(
                'Ana',
                new Map<String, Object>{ 'Email' => 'ana@example.org', 'PW_Email_Opt_In__c' => true }
            );
            Contact ben = person(
                'Ben',
                new Map<String, Object>{ 'Email' => 'ben@example.org', 'PW_Email_Opt_In__c' => true }
            );
            Contact cy = person(
                'Cy',
                new Map<String, Object>{ 'Email' => 'cy@example.org', 'PW_Email_Opt_In__c' => false }
            );
            PW_NudgeRequestDto request = new PW_NudgeRequestDto();
            request.contactIds = new List<Id>{ ana.Id, ben.Id, cy.Id };
            request.templateKey = 'PW_We_Miss_You';
            request.personalNote = 'We have new Saturday shifts. Hope to see you!';

            List<PW_RecordResultDto> results = service().sendNudges(request);

            Assert.areEqual(3, results.size(), 'One result each');
            Assert.isTrue(results[0].success && results[1].success, 'Ana and Ben are reached');
            Assert.isFalse(results[2].success, 'Cy did not opt in');
            Assert.areEqual('PW_Error_Msg_No_Recipients', results[2].errorKey, 'Says why');
            Assert.areEqual(2, sender.sent.size(), 'Two emails');
            Assert.areEqual(request.personalNote, sender.sent[0].mergeValues.get('personalNote'), 'With the note');
            Assert.isNotNull(reread(ana.Id).PW_Last_Nudged_On__c, 'Ana was nudged');
            Assert.isNull(reread(cy.Id).PW_Last_Nudged_On__c, 'Cy was not');

            List<String> refusals = new List<String>();
            for (String key : new List<String>{ 'PW_Shift_Reminder', null }) {
                request.templateKey = key;
                try {
                    service().sendNudges(request);
                } catch (PW_Exception error) {
                    refusals.add(error.getLabelKey());
                }
            }
            request.templateKey = 'PW_New_Shifts_Nudge';
            request.contactIds = new List<Id>{ cy.Id };
            try {
                service().sendNudges(request);
            } catch (PW_Exception error) {
                refusals.add(error.getLabelKey());
            }
            request.contactIds = PW_RestTestSupport.ids(201);
            try {
                service().sendNudges(request);
            } catch (PW_Exception error) {
                refusals.add(error.getLabelKey());
            }
            Assert.areEqual(
                new List<String>{
                    'PW_Error_Validation',
                    'PW_Error_Validation',
                    'PW_Error_Msg_No_Recipients',
                    'PW_Error_Too_Many'
                },
                refusals,
                'Other templates, no one reachable, and too many are refused'
            );
        }
    }

    @IsTest
    static void donorFlagsComeFromPortwoodGiftsWithoutNpsp() {
        System.runAs(admin()) {
            Contact ana = person('Ana', new Map<String, Object>());
            Contact ben = person('Ben', new Map<String, Object>{ 'PW_Is_Donor__c' => true });
            PW_TestDataFactoryProviderSlots.gift()
                .put('PW_Contact__c', ana.Id)
                .put('PW_Amount__c', 50)
                .put('PW_Status__c', 'Received')
                .put('PW_Gift_Date__c', Date.today().addDays(-40))
                .insertOne();

            List<PW_DonorFlagDto> flags = service().refreshDonorFlags(new List<Id>{ ana.Id, ben.Id });

            Assert.areEqual(2, flags.size(), 'One flag each');
            Assert.isTrue(flags[0].donor, 'Ana gives');
            Assert.areEqual('Portwood', flags[0].source, 'A Portwood gift');
            Assert.areEqual(Date.today().addDays(-40), flags[0].lastGiftDate, '40 days ago');
            Assert.isFalse(flags[1].donor, 'Ben does not');
            Assert.areEqual('None', flags[1].source, 'No source');
            Assert.isTrue(reread(ana.Id).PW_Is_Donor__c, 'Saved for Ana');
            Assert.isFalse(reread(ben.Id).PW_Is_Donor__c, 'Cleared for Ben');
            try {
                service().refreshDonorFlags(PW_RestTestSupport.ids(201));
                Assert.fail('Too many');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Too_Many', error.getLabelKey(), 'Too many');
            }
        }
    }

    @IsTest
    static void scoring200PeopleStaysInsideItsBudget() {
        System.runAs(admin()) {
            List<Contact> people = PW_TestDataFactory.createContacts(200);
            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
                .put('PW_Start__c', Datetime.now().addDays(-3))
                .put('PW_End__c', Datetime.now().addDays(-3).addHours(2))
                .insertOne();
            List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
            for (Contact each : people) {
                rows.add(
                    new Map<Schema.SObjectField, Object>{
                        PW_Assignment__c.PW_Shift__c => shift.Id,
                        PW_Assignment__c.PW_Contact__c => each.Id,
                        PW_Assignment__c.PW_Status__c => 'Completed'
                    }
                );
            }
            PW_TestDataFactoryScheduling.assignment().insertRows(rows);
            Test.startTest();
            Integer scored = service().scoreVolunteers(new List<Id>(new Map<Id, Contact>(people).keySet()));
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();
            Assert.areEqual(200, scored, 'All 200');
            Assert.isTrue(queries <= 3, 'At most 3 queries, used ' + queries);
            Assert.areEqual(1, statements, 'One DML statement');
        }
    }
}

/**
 * Tests for the survey invites (card INC-002): one email to each person who came to a shift or
 * event that ended in the last 3 days, never twice, none for people who did not come, and a failed
 * send tried again.
 */
@IsTest(
    testFor='ApexClass:PW_IncidentsSurveysSystem, ApexClass:PW_IncidentsSurveysService, ApexClass:PW_IncidentsSurveysInvites'
)
private class PW_IncidentsSurveysSystemTest {
    @IsTest
    static void peopleWhoCameAreInvitedOnce() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            List<Contact> people = PW_TestDataFactory.contact().insertMany(5);
            PW_Shift__c saturday = PW_TestDataFactoryScheduling.shift()
                .withStart(Datetime.now().addHours(-4))
                .withEnd(Datetime.now().addHours(-1))
                .insertOne();
            List<Map<SObjectField, Object>> bookings = new List<Map<SObjectField, Object>>();
            for (String status : new List<String>{ 'Completed', 'No Show', 'Cancelled' }) {
                bookings.add(
                    new Map<SObjectField, Object>{
                        PW_Assignment__c.PW_Shift__c => saturday.Id,
                        PW_Assignment__c.PW_Contact__c => people[bookings.size()].Id,
                        PW_Assignment__c.PW_Status__c => status
                    }
                );
            }
            PW_TestDataFactoryScheduling.assignment().insertRows(bookings);
            PW_Event__c fair = PW_TestDataFactoryEvents.event()
                .withStart(Datetime.now().addHours(-6))
                .withEnd(Datetime.now().addHours(-2))
                .insertOne();
            PW_TestDataFactoryEvents.registration()
                .withEvent(fair.Id)
                .withRegistrant(people[3].Id)
                .withStatus('Attended')
                .insertOne();
            PW_TestDataFactoryEvents.registration().withEvent(fair.Id).withRegistrant(people[4].Id).insertOne();
            Integer first;
            Integer again;
            System.runAs(PW_IncidentsSafetyTestSupport.staff(null)) {
                first = service().sendSurveyInvites(Datetime.now());
                again = service().sendSurveyInvites(Datetime.now().addHours(1));
            }
            Assert.areEqual(2, first, 'Ava came to the shift and Dee to the fair');
            Assert.areEqual(0, again, 'Nobody is invited twice');
            List<PW_TemplatedSendDto> sent = PW_IncidentsSafetyTestSupport.sends.all;
            Assert.areEqual(2, sent.size(), 'Two emails in all');
            Assert.areEqual(people[0].Id, sent[0].contactId, 'Ava is invited');
            Assert.areEqual(saturday.Id, sent[0].relatedRecordId, 'About the shift');
            Assert.areEqual('PW_Survey_Invite', sent[0].templateKey, 'With the survey invite');
            Assert.areEqual(saturday.Name, sent[0].mergeValues.get('what'), 'Naming the shift');
            Assert.isNotNull(sent[0].mergeValues.get('day'), 'With the day');
            Assert.isTrue(sent[0].mergeValues.get('link').endsWith('/#/surveys'), 'Linking to the surveys page');
            Assert.areEqual(people[3].Id, sent[1].contactId, 'Dee is invited');
            Assert.areEqual(fair.Id, sent[1].relatedRecordId, 'About the fair');
            Assert.areEqual(
                1,
                [SELECT COUNT() FROM PW_Assignment__c WHERE PW_Survey_Sent_On__c != NULL WITH SYSTEM_MODE],
                'Only Ava is stamped'
            );
            Assert.areEqual(
                1,
                [SELECT COUNT() FROM PW_Registration__c WHERE PW_Survey_Sent_On__c != NULL WITH SYSTEM_MODE],
                'Only Dee is stamped'
            );
        }
    }

    @IsTest
    static void onlyTheLastThreeDaysAreInvited() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            Contact ava = PW_TestDataFactory.contact().insertOne();
            List<Map<SObjectField, Object>> shifts = new List<Map<SObjectField, Object>>();
            for (Integer hoursAgo : new List<Integer>{ 4 * 24, -1 }) {
                shifts.add(
                    new Map<SObjectField, Object>{
                        PW_Shift__c.PW_Start__c => Datetime.now().addHours(-hoursAgo - 3),
                        PW_Shift__c.PW_End__c => Datetime.now().addHours(-hoursAgo)
                    }
                );
            }
            List<PW_Shift__c> saved = PW_TestDataFactoryScheduling.shift().insertRows(shifts);
            for (PW_Shift__c shift : saved) {
                PW_TestDataFactoryScheduling.assignment()
                    .withShift(shift.Id)
                    .withContact(ava.Id)
                    .withStatus('Completed')
                    .insertOne();
            }
            Integer sent;
            Integer writes;
            System.runAs(PW_IncidentsSafetyTestSupport.staff(null)) {
                writes = Limits.getDmlStatements();
                sent = service().sendSurveyInvites(null);
                writes = Limits.getDmlStatements() - writes;
            }
            Assert.areEqual(0, sent, 'A shift from 4 days ago, or one not over yet, gets no invite');
            Assert.areEqual(0, writes, 'Nothing is written');
            Assert.isTrue(PW_IncidentsSafetyTestSupport.sends.all.isEmpty(), 'No email');
        }
    }

    @IsTest
    static void aFailedSendIsTriedAgainAndOneThatCanNeverGoIsNot() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            List<Contact> people = PW_TestDataFactory.contact().insertMany(2);
            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
                .withStart(Datetime.now().addHours(-4))
                .withEnd(Datetime.now().addHours(-1))
                .insertOne();
            List<Map<SObjectField, Object>> bookings = new List<Map<SObjectField, Object>>();
            for (Contact person : people) {
                bookings.add(
                    new Map<SObjectField, Object>{
                        PW_Assignment__c.PW_Shift__c => shift.Id,
                        PW_Assignment__c.PW_Contact__c => person.Id,
                        PW_Assignment__c.PW_Status__c => 'Completed'
                    }
                );
            }
            List<PW_Assignment__c> saved = PW_TestDataFactoryScheduling.assignment().insertRows(bookings);
            PW_ServiceRegistry.setOverride(
                'PW_MessagingSendsService',
                new Refusing(
                    new Map<Id, String>{
                        people[0].Id => PW_IncidentsSurveysInvites.LABEL_NO_RECIPIENT,
                        people[1].Id => 'PW_Error_Msg_Daily_Limit'
                    }
                )
            );
            Integer sent;
            Integer again;
            System.runAs(PW_IncidentsSafetyTestSupport.staff(null)) {
                sent = PW_IncidentsServices.surveys().sendSurveyInvites(Datetime.now());
                Assert.isFalse(PW_IncidentsSurveysInvites.invitesLeft(), 'A short call leaves nothing for another run');
                again = service().sendSurveyInvites(Datetime.now().addHours(1));
            }
            Assert.areEqual(0, sent, 'An email that was not sent is not counted');
            Assert.areEqual(1, again, 'The send that failed goes out on the next try');
            Assert.areEqual(1, PW_IncidentsSafetyTestSupport.sends.all.size(), 'Only once');
            Assert.areEqual(people[1].Id, PW_IncidentsSafetyTestSupport.sends.all[0].contactId, 'To the second person');
            Map<Id, PW_Assignment__c> stamped = new Map<Id, PW_Assignment__c>(
                [SELECT PW_Survey_Sent_On__c FROM PW_Assignment__c WHERE Id IN :saved WITH SYSTEM_MODE]
            );
            Assert.isNotNull(stamped.get(saved[0].Id).PW_Survey_Sent_On__c, 'No address: stamped, never tried again');
            Assert.isNotNull(stamped.get(saved[1].Id).PW_Survey_Sent_On__c, 'Stamped once it went');
        }
    }

    private static PW_IIncidentsSurveysService service() {
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', PW_IncidentsSafetyTestSupport.sends);
        return PW_IncidentsServices.surveys();
    }

    /** Answers every send with a failure, with the error Messaging gives for each person. */
    private class Refusing implements PW_IMessagingSendsService {
        private final Map<Id, String> errorByContact;

        Refusing(Map<Id, String> errorByContact) {
            this.errorByContact = errorByContact;
        }

        /**
         * Refuses every send.
         * @param batch the sends
         * @return a failure for each
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> batch) {
            List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
            for (PW_TemplatedSendDto send : batch) {
                PW_RecordResultDto result = new PW_RecordResultDto();
                result.success = false;
                result.errorKey = errorByContact.get(send.contactId);
                results.add(result);
            }
            return results;
        }

        /**
         * Not used by surveys.
         * @param asOf ignored
         * @return 0
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }
    }
}

/**
 * Tests for telling the safety contacts (card INC-001): email to each safety officer and the
 * Safety Inbox, in-app notifications, nobody to tell, and 200 incidents in one call.
 */
@IsTest(
    testFor='ApexClass:PW_IncidentsSafetySystem, ApexClass:PW_IncidentsSafetyAlerts, ApexClass:PW_IncidentsSafetyService'
)
private class PW_IncidentsSafetySystemTest {
    @IsTest
    static void everySafetyContactIsToldByEmailAndInApp() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            User sam = PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.SAFETY_OFFICER);
            User sid = PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.SAFETY_OFFICER);
            PW_IncidentsSafetyAlerts.settings = new PW_Settings__mdt(PW_Safety_Email__c = 'Safety@Example.org');
            PW_Incident__c incident = PW_TestDataFactoryOperations.incident().withSeverity('Critical').insertOne();
            Integer told = PW_IncidentsSafetyTestSupport.service()
                .notifySafetyContacts(new List<Id>{ incident.Id, null });
            Assert.isTrue(told >= 3, 'Sam, Sid, and the Safety Inbox: ' + told);
            Assert.areEqual(
                incident.Id,
                PW_IncidentsSafetyTestSupport.sends.toUser(sam.Id)[0].relatedRecordId,
                'Sam is told'
            );
            Assert.areEqual(
                incident.Id,
                PW_IncidentsSafetyTestSupport.sends.toUser(sid.Id)[0].relatedRecordId,
                'Sid is told'
            );
            Assert.areEqual(
                1,
                PW_IncidentsSafetyTestSupport.sends.toAddress('Safety@Example.org').size(),
                'The Safety Inbox is told'
            );
            Assert.areEqual(0, PW_IncidentsSafetyTestSupport.service().notifySafetyContacts(null), 'Nothing to tell');
        }
    }

    @IsTest
    static void nobodyToTellIsRefused() {
        PW_IncidentsSafetyTestSupport.removeRealSafetyOfficers();
        PW_IncidentsSafetyAlerts.settings = new PW_Settings__mdt();
        String key;
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            PW_Incident__c incident = PW_TestDataFactoryOperations.incident().withSeverity('High').insertOne();
            try {
                PW_IncidentsSafetyTestSupport.service().notifySafetyContacts(new List<Id>{ incident.Id });
            } catch (Exception error) {
                key = PW_IncidentsSafetyTestSupport.labelKeyOf(error);
            }
        }
        Assert.areEqual('PW_Error_Inc_No_Safety_Contact', key, 'Nobody gets incident alerts');
        Assert.areEqual(0, PW_IncidentsSafetyTestSupport.sends.all.size(), 'No message is sent');
    }

    @IsTest
    static void twoHundredIncidentsAreToldWithinBudget() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            User sam = PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.SAFETY_OFFICER);
            List<PW_Incident__c> rows = PW_TestDataFactoryOperations.incident().withSeverity('High').insertMany(200);
            List<Id> ids = new List<Id>(new Map<Id, PW_Incident__c>(rows).keySet());
            PW_IIncidentsSafetyService safety = PW_IncidentsSafetyTestSupport.service();
            Test.startTest();
            safety.notifySafetyContacts(ids);
            Integer queries = Limits.getQueries();
            Integer writes = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();
            Assert.isTrue(queries <= 3 && writes <= 1, 'Within 3 SOQL and 1 DML: ' + queries + ', ' + writes);
            Assert.isTrue(cpu <= 1500, 'Within 1500 ms of CPU: ' + cpu);
            Set<Id> told = new Set<Id>();
            for (PW_TemplatedSendDto send : PW_IncidentsSafetyTestSupport.sends.toUser(sam.Id)) {
                told.add(send.relatedRecordId);
            }
            Assert.areEqual(200, told.size(), 'Sam is told about every incident');
        }
    }

    @IsTest
    static void theSafetyOfficerFollowsUpAnIncidentACoordinatorReported() {
        User casey = PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.COORDINATOR);
        User sam = PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.SAFETY_OFFICER);
        Id incidentId;
        System.runAs(casey) {
            incidentId = PW_IncidentsSafetyTestSupport.service()
                .reportIncident(PW_IncidentsSafetyTestSupport.draft(PW_IncidentsSafetyTestSupport.shift().Id))
                .incidentId;
        }
        PW_IncidentViewDto view;
        System.runAs(sam) {
            Test.startTest();
            view = PW_IncidentsSafetyTestSupport.service()
                .updateIncident(PW_IncidentsSafetyTestSupport.followUp(incidentId, 'Investigating', 'Called them.'));
            Test.stopTest();
        }
        Assert.areEqual('Investigating', view.status, 'The follow-up is saved');
        Assert.areEqual('A volunteer cut a hand on a box cutter.', view.whatHappened, 'with the private details');
        PW_Incident__c record = [
            SELECT OwnerId, PW_Status__c
            FROM PW_Incident__c
            WHERE Id = :incidentId
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Investigating', record.PW_Status__c, 'Saved');
        Assert.areEqual(casey.Id, record.OwnerId, 'Still the reporter\'s: nothing was shared');
    }
}

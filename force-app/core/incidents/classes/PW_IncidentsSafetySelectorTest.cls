/**
 * Tests for the reads and follow-ups the Safety part runs as the caller (card INC-001): the
 * incident list with and without private details, and the safety officer's follow-up.
 */
@IsTest(
    testFor='ApexClass:PW_IncidentsSafetySelector, ApexClass:PW_IncidentsSafetyService, ApexClass:PW_IncidentsSafetyViews'
)
private class PW_IncidentsSafetySelectorTest {
    @IsTest
    static void theSafetyOfficerListsIncidentsByStatusWithTheirDetails() {
        User sam = PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.SAFETY_OFFICER);
        PW_IncidentsSafetyTestSupport.incidents(new List<String>{ 'Open', 'Closed', 'Investigating' });
        PW_IncidentFilterDto filter = new PW_IncidentFilterDto();
        filter.statuses = new List<String>{ 'Open', 'Investigating' };
        filter.severities = new List<String>();
        filter.range = new PW_DateRangeDto();
        filter.range.startDate = Date.today().addDays(-1);
        filter.range.endDate = Date.today();
        List<PW_IncidentViewDto> listed;
        Integer queries;
        System.runAs(sam) {
            Test.startTest();
            listed = PW_IncidentsSafetyTestSupport.service().listIncidents(filter);
            queries = Limits.getQueries();
            Test.stopTest();
        }
        Assert.isTrue(queries <= 2, 'Within 2 SOQL: ' + queries);
        Assert.areEqual(2, listed.size(), 'Open and Investigating only');
        for (PW_IncidentViewDto view : listed) {
            Assert.areNotEqual('Closed', view.status, 'No closed incident');
            Assert.isTrue(view.whatHappened.startsWith('Test incident'), 'The safety officer sees What Happened');
        }
    }

    @IsTest
    static void aListWithABadRangeOrValueIsRefused() {
        User sam = PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.SAFETY_OFFICER);
        PW_IncidentFilterDto backwards = new PW_IncidentFilterDto();
        backwards.range = new PW_DateRangeDto();
        backwards.range.startDate = Date.today().addDays(-1);
        backwards.range.endDate = Date.today().addDays(-5);
        PW_IncidentFilterDto unknown = new PW_IncidentFilterDto();
        unknown.severities = new List<String>{ 'Apocalyptic' };
        List<String> keys = new List<String>();
        System.runAs(sam) {
            for (PW_IncidentFilterDto filter : new List<PW_IncidentFilterDto>{ backwards, unknown }) {
                try {
                    PW_IncidentsSafetyTestSupport.service().listIncidents(filter);
                } catch (Exception error) {
                    keys.add(PW_IncidentsSafetyTestSupport.labelKeyOf(error));
                }
            }
        }
        Assert.areEqual(
            new List<String>{ PW_Exception.LABEL_VALIDATION, PW_Exception.LABEL_VALIDATION },
            keys,
            'Both are refused'
        );
    }

    @IsTest
    static void theSafetyOfficerMovesAnIncidentTowardClosed() {
        User sam = PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.SAFETY_OFFICER);
        PW_Incident__c incident = PW_IncidentsSafetyTestSupport.incidents(new List<String>{ 'Open' })[0];
        PW_IncidentUpdateDto change = PW_IncidentsSafetyTestSupport.followUp(
            incident.Id,
            'Investigating',
            'Called the volunteer. The cut is healing.'
        );
        change.followUpDue = Date.today().addDays(7);
        change.neededMedicalCare = true;
        PW_IncidentViewDto view;
        Integer queries;
        Integer writes;
        System.runAs(sam) {
            Test.startTest();
            view = PW_IncidentsSafetyTestSupport.service().updateIncident(change);
            queries = Limits.getQueries();
            writes = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.isTrue(queries <= 2 && writes <= 1, 'Within 2 SOQL and 1 DML: ' + queries + ', ' + writes);
        Assert.areEqual('Investigating', view.status, 'The new status');
        Assert.isTrue(view.neededMedicalCare, 'The safety officer sees Needed Medical Care');
        PW_Incident__c record = PW_IncidentsSafetyTestSupport.saved()[0];
        Assert.areEqual('Investigating', record.PW_Status__c, 'Saved');
        Assert.areEqual(Date.today().addDays(7), record.PW_Follow_Up_On__c, 'Follow Up On');
        String name = [SELECT Name FROM User WHERE Id = :sam.Id WITH SYSTEM_MODE].Name;
        Assert.areEqual(
            String.valueOf(Date.today()) + ' ' + name + ': Called the volunteer. The cut is healing.',
            record.PW_Follow_Up_Notes__c,
            'The note has its date and author'
        );
    }

    @IsTest
    static void aFollowUpNoteGoesAboveTheEarlierOnes() {
        User sam = PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.SAFETY_OFFICER);
        String earlier = '2026-12-06 Sid Safety: Cut cleaned and bandaged.';
        PW_Incident__c incident = PW_TestDataFactoryOperations.incident()
            .put('PW_Follow_Up_Notes__c', earlier)
            .insertOne();
        System.runAs(sam) {
            PW_IncidentsSafetyTestSupport.service()
                .updateIncident(
                    PW_IncidentsSafetyTestSupport.followUp(incident.Id, 'Open', 'Volunteer is back at work.')
                );
            PW_IncidentsSafetyTestSupport.service()
                .updateIncident(PW_IncidentsSafetyTestSupport.followUp(incident.Id, 'Open', ' '));
        }
        String notes = PW_IncidentsSafetyTestSupport.saved()[0].PW_Follow_Up_Notes__c;
        Assert.isTrue(notes.startsWith(String.valueOf(Date.today())), 'The new note is first: ' + notes);
        Assert.isTrue(notes.contains(': Volunteer is back at work.\n\n'), 'with its text');
        Assert.isTrue(notes.endsWith('\n\n' + earlier), 'The earlier note is unchanged below it');
    }

    @IsTest
    static void onlyASafetyOfficerFollowsUpAndClosingNeedsAnOutcome() {
        User casey = PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.COORDINATOR);
        User sam = PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.SAFETY_OFFICER);
        PW_Incident__c incident = PW_IncidentsSafetyTestSupport.incidents(new List<String>{ 'Investigating' })[0];
        PW_Incident__c gone = PW_IncidentsSafetyTestSupport.incidents(new List<String>{ 'Open' })[0];
        delete as system gone;
        PW_IncidentUpdateDto close = PW_IncidentsSafetyTestSupport.followUp(incident.Id, 'Closed', 'All done.');
        List<String> keys = new List<String>();
        System.runAs(casey) {
            close.outcome = 'Resolved';
            try {
                PW_IncidentsSafetyTestSupport.service().updateIncident(close);
            } catch (Exception error) {
                keys.add(PW_IncidentsSafetyTestSupport.labelKeyOf(error));
            }
        }
        System.runAs(sam) {
            close.outcome = null;
            for (
                PW_IncidentUpdateDto change : new List<PW_IncidentUpdateDto>{
                    close,
                    PW_IncidentsSafetyTestSupport.followUp(gone.Id, 'Open', null),
                    null
                }
            ) {
                try {
                    PW_IncidentsSafetyTestSupport.service().updateIncident(change);
                } catch (Exception error) {
                    keys.add(PW_IncidentsSafetyTestSupport.labelKeyOf(error));
                }
            }
            Assert.areEqual(
                'Investigating',
                PW_IncidentsSafetyTestSupport.saved()[0].PW_Status__c,
                'Still Investigating'
            );
            close.outcome = 'Resolved';
            Assert.areEqual(
                'Closed',
                PW_IncidentsSafetyTestSupport.service().updateIncident(close).status,
                'Closed with an outcome'
            );
        }
        Assert.areEqual(
            new List<String>{
                PW_Exception.LABEL_NOT_AUTHORIZED,
                'PW_Error_Inc_Needs_Outcome',
                'PW_Error_Not_Found',
                PW_Exception.LABEL_VALIDATION
            },
            keys,
            'A coordinator, closing without an outcome, a deleted incident, and no follow-up are refused'
        );
        Assert.areEqual('Resolved', PW_IncidentsSafetyTestSupport.saved()[0].PW_Outcome__c, 'The outcome is saved');
    }
}

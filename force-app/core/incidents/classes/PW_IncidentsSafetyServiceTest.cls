/**
 * Tests for reporting incidents in the Safety part of the Incidents service (card INC-001): from
 * the Console and from the lead roster, with Messaging swapped for a double that records each send.
 */
@IsTest(
    testFor='ApexClass:PW_IncidentsSafetyService, ApexClass:PW_IncidentsSafetyChecks, ApexClass:PW_IncidentsSafetyViews'
)
private class PW_IncidentsSafetyServiceTest {
    @IsTest
    static void aCoordinatorReportsAnIncidentAndTheSafetyOfficerIsTold() {
        User casey = PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.COORDINATOR);
        User sam = PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.SAFETY_OFFICER);
        PW_IncidentViewDto view;
        Integer queries;
        Integer writes;
        System.runAs(casey) {
            PW_Shift__c saturday = PW_IncidentsSafetyTestSupport.shift();
            PW_IIncidentsSafetyService safety = PW_IncidentsSafetyTestSupport.service();
            Test.startTest();
            view = safety.reportIncident(PW_IncidentsSafetyTestSupport.draft(saturday.Id));
            queries = Limits.getQueries();
            writes = Limits.getDmlStatements();
            Test.stopTest();
            Assert.areEqual(
                saturday.Id,
                PW_IncidentsSafetyTestSupport.saved()[0].PW_Shift__c,
                'The incident is on the shift'
            );
        }
        // The budget is 10 SOQL and 2 DML, counting Messaging.sendTemplated (4 SOQL, 1 DML), which a
        // double stands in for here.
        Assert.isTrue(queries <= 6 && writes <= 1, 'Within 10 SOQL and 2 DML: ' + queries + ', ' + writes);
        Assert.areEqual('Injury', view.kind, 'Kind');
        Assert.areEqual('High', view.severity, 'Severity');
        Assert.areEqual('Open', view.status, 'A new report is Open');
        Assert.isNotNull(view.shiftName, 'The shift name');
        Assert.isTrue(view.name.startsWith('INC-'), 'The incident number: ' + view.name);
        Assert.isNull(view.whatHappened, 'A reporter does not get the private details back');
        PW_Incident__c record = PW_IncidentsSafetyTestSupport.saved()[0];
        Assert.areEqual('A volunteer cut a hand on a box cutter.', record.PW_Description__c, 'What Happened');
        Assert.areEqual('Cleaned the cut and put on a bandage.', record.PW_Action_Taken__c, 'What Was Done');
        Assert.areEqual('Yes', record.PW_Anyone_Hurt__c, 'Anyone Hurt');
        PW_TemplatedSendDto alert = PW_IncidentsSafetyTestSupport.sends.toUser(sam.Id)[0];
        Assert.areEqual('PW_Incident_Alert', alert.templateKey, 'The alert template');
        Assert.areEqual(view.incidentId, alert.relatedRecordId, 'The alert names the incident');
        Assert.areEqual('High', alert.mergeValues.get('level'), 'The severity is merged');
        Assert.isTrue(alert.mergeValues.get('link').endsWith(view.incidentId), 'The link opens the incident');
        System.runAs(casey) {
            List<PW_IncidentViewDto> listed = PW_IncidentsSafetyTestSupport.service().listIncidents(null);
            Assert.areEqual(1, listed.size(), 'The coordinator sees the report');
            Assert.isNull(listed[0].whatHappened, 'without What Happened');
            Assert.isNull(listed[0].whatWasDone, 'or What Was Done');
        }
    }

    @IsTest
    static void aReportWithMissingOrBadAnswersIsRefused() {
        User casey = PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.COORDINATOR);
        PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.SAFETY_OFFICER);
        List<String> keys = new List<String>();
        System.runAs(casey) {
            PW_Shift__c saturday = PW_IncidentsSafetyTestSupport.shift();
            List<PW_IncidentDraftDto> drafts = new List<PW_IncidentDraftDto>{ null };
            for (Integer i = 0; i < 6; i++) {
                drafts.add(PW_IncidentsSafetyTestSupport.draft(saturday.Id));
            }
            drafts[1].occurredAt = null;
            drafts[1].description = null;
            drafts[2].occurredAt = Datetime.now().addDays(1);
            drafts[3].kind = 'Earthquake';
            drafts[4].description = ' ';
            drafts[5].whatWasDone = 'x'.repeat(PW_IncidentsSafetyChecks.TEXT_MAX + 1);
            drafts[6].shiftId = casey.Id;
            for (PW_IncidentDraftDto each : drafts) {
                try {
                    PW_IncidentsSafetyTestSupport.service().reportIncident(each);
                    keys.add('saved');
                } catch (PW_Exception.ValidationException error) {
                    keys.add(error.getLabelKey());
                }
            }
        }
        for (String key : keys) {
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, key, 'Each bad draft is refused: ' + keys);
        }
        Assert.areEqual(0, PW_IncidentsSafetyTestSupport.saved().size(), 'No incident is saved');
        Assert.areEqual(0, PW_IncidentsSafetyTestSupport.sends.all.size(), 'No message is sent');
    }

    @IsTest
    static void aUserWithoutPortwoodAccessCannotReport() {
        User una = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        PW_Shift__c saturday = PW_IncidentsSafetyTestSupport.shift();
        String key;
        System.runAs(una) {
            try {
                PW_IncidentsSafetyTestSupport.service()
                    .reportIncident(PW_IncidentsSafetyTestSupport.draft(saturday.Id));
            } catch (Exception error) {
                key = PW_IncidentsSafetyTestSupport.labelKeyOf(error);
            }
        }
        Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, key, 'The call is refused');
        Assert.areEqual(0, PW_IncidentsSafetyTestSupport.saved().size(), 'No incident is saved');
    }

    @IsTest
    static void aReportCannotNameARecordTheReporterCannotSee() {
        // A chapter coordinator sees only the programs shared with their chapter, not this one.
        User chapterCoordinator = PW_IncidentsSafetyTestSupport.staff('PW_Chapter_Coordinator');
        Id hidden = PW_TestDataFactoryEvents.event().insertOne().Id;
        String key;
        System.runAs(chapterCoordinator) {
            PW_IncidentDraftDto report = PW_IncidentsSafetyTestSupport.draft(null);
            report.eventId = hidden;
            try {
                PW_IncidentsSafetyTestSupport.service().reportIncident(report);
            } catch (Exception error) {
                key = PW_IncidentsSafetyTestSupport.labelKeyOf(error);
            }
        }
        Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, key, 'A record the reporter cannot see is refused');
        Assert.areEqual(0, PW_IncidentsSafetyTestSupport.saved().size(), 'No incident is saved');
    }

    @IsTest
    static void aReportIsKeptWhenNobodyGetsAlerts() {
        PW_IncidentsSafetyTestSupport.removeRealSafetyOfficers();
        User casey = PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.COORDINATOR);
        System.runAs(casey) {
            PW_Shift__c saturday = PW_IncidentsSafetyTestSupport.shift();
            PW_IncidentViewDto view = PW_IncidentsSafetyTestSupport.service()
                .reportIncident(PW_IncidentsSafetyTestSupport.draft(saturday.Id));
            Assert.isNotNull(view.incidentId, 'The report is saved');
        }
        Assert.areEqual(1, PW_IncidentsSafetyTestSupport.saved().size(), 'The report is kept');
        Assert.areEqual(0, PW_IncidentsSafetyTestSupport.sends.all.size(), 'Nobody is emailed');
    }

    @IsTest
    static void aLeadReportsForTheirShiftAndThePersonOnIt() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            User sam = PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.SAFETY_OFFICER);
            List<Contact> people = PW_TestDataFactory.createContacts(2);
            PW_Shift__c saturday = PW_IncidentsSafetyTestSupport.shift();
            saturday.PW_Lead_Contact__c = people[0].Id;
            update as system saturday;
            PW_TestDataFactoryScheduling.assignment()
                .insertRows(
                    new List<Map<SObjectField, Object>>{
                        new Map<SObjectField, Object>{
                            PW_Assignment__c.PW_Shift__c => saturday.Id,
                            PW_Assignment__c.PW_Contact__c => people[1].Id,
                            PW_Assignment__c.PW_Status__c => 'Confirmed'
                        }
                    }
                );
            PW_IncidentDraftDto report = PW_IncidentsSafetyTestSupport.draft(saturday.Id);
            report.kind = 'Near Miss';
            report.severity = 'Medium';
            report.involvedContactId = people[1].Id;
            PW_IncidentViewDto view;
            Integer queries;
            System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
                PW_IIncidentsSafetyService safety = PW_IncidentsSafetyTestSupport.service();
                Test.startTest();
                view = safety.reportLedIncident(new PW_Identity(people[0].Id, PW_Identity.MODE_LEAD, null), report);
                queries = Limits.getQueries();
                Test.stopTest();
            }
            Assert.isTrue(queries <= 5, 'Within 5 SOQL: ' + queries);
            Assert.areEqual('Open', view.status, 'A new report is Open');
            PW_Incident__c record = PW_IncidentsSafetyTestSupport.saved()[0];
            Assert.areEqual(saturday.Id, record.PW_Shift__c, 'On the shift');
            Assert.areEqual('Medium', record.PW_Severity__c, 'Severity');
            Assert.areEqual(people[0].Id, record.PW_Reported_By__c, 'Reported By the lead');
            Assert.areEqual(people[1].Id, record.PW_Contact__c, 'The person on the shift');
            Assert.areEqual(
                view.incidentId,
                PW_IncidentsSafetyTestSupport.sends.toUser(sam.Id)[0].relatedRecordId,
                'The safety officer is told'
            );
        }
    }

    @IsTest
    static void aLeadCannotReportForAnotherShiftOrPerson() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            List<Contact> people = PW_TestDataFactory.createContacts(3);
            List<PW_Shift__c> shifts = new List<PW_Shift__c>{
                PW_IncidentsSafetyTestSupport.shift(),
                PW_IncidentsSafetyTestSupport.shift()
            };
            shifts[0].PW_Lead_Contact__c = people[0].Id;
            shifts[1].PW_Lead_Contact__c = people[1].Id;
            update as system shifts;
            PW_Identity leo = new PW_Identity(people[0].Id, PW_Identity.MODE_LEAD, null);
            PW_IncidentDraftDto otherShift = PW_IncidentsSafetyTestSupport.draft(shifts[1].Id);
            PW_IncidentDraftDto stranger = PW_IncidentsSafetyTestSupport.draft(shifts[0].Id);
            stranger.involvedContactId = people[2].Id;
            PW_IncidentDraftDto otherEvent = PW_IncidentsSafetyTestSupport.draft(shifts[0].Id);
            otherEvent.eventId = PW_TestDataFactoryEvents.event().insertOne().Id;
            PW_IncidentDraftDto noShift = PW_IncidentsSafetyTestSupport.draft(null);
            List<String> keys = new List<String>();
            for (
                PW_IncidentDraftDto each : new List<PW_IncidentDraftDto>{ otherShift, stranger, otherEvent, noShift }
            ) {
                try {
                    PW_IncidentsSafetyTestSupport.service().reportLedIncident(leo, each);
                    keys.add('saved');
                } catch (Exception error) {
                    keys.add(PW_IncidentsSafetyTestSupport.labelKeyOf(error));
                }
            }
            Assert.areEqual(
                new List<String>{
                    'PW_Error_Hrs_Not_Your_Shift',
                    'PW_Error_Not_Found',
                    'PW_Error_Not_Found',
                    PW_Exception.LABEL_VALIDATION
                },
                keys,
                'Another shift, a person or event outside it, and no shift are refused'
            );
            Assert.areEqual(0, PW_IncidentsSafetyTestSupport.saved().size(), 'No incident is saved');
        }
    }

    @IsTest
    static void aSessionWithoutTheLeadScopeIsRefusedBeforeAnyQuery() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            Contact leo = PW_TestDataFactory.createContacts(1)[0];
            PW_IncidentDraftDto report = PW_IncidentsSafetyTestSupport.draft(null);
            List<String> keys = new List<String>();
            Integer queries = Limits.getQueries();
            for (
                PW_Identity identity : new List<PW_Identity>{
                    null,
                    new PW_Identity(leo.Id, PW_Identity.MODE_MAGIC_LINK, null)
                }
            ) {
                try {
                    PW_IncidentsSafetyTestSupport.service().reportLedIncident(identity, report);
                } catch (Exception error) {
                    keys.add(PW_IncidentsSafetyTestSupport.labelKeyOf(error));
                }
            }
            Assert.areEqual(queries, Limits.getQueries(), 'No query ran');
            Assert.areEqual(
                new List<String>{ PW_Exception.LABEL_NOT_AUTHORIZED, PW_Exception.LABEL_NOT_AUTHORIZED },
                keys,
                'Both are refused'
            );
        }
    }

    @IsTest
    static void aReportTakesItsPlaceFromTheShiftElseTheEventElseThePick() {
        User casey = PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.COORDINATOR);
        PW_IncidentsSafetyTestSupport.staff(PW_IncidentsSafetyTestSupport.SAFETY_OFFICER);
        List<Id> places = new List<Id>();
        List<Id> reported = new List<Id>();
        String refusal;
        System.runAs(casey) {
            for (String name : new List<String>{ 'North Warehouse', 'Riverside Park', 'Main Office' }) {
                places.add(PW_TestDataFactoryPrograms.location().put('Name', name).insertOne().Id);
            }
            PW_Shift__c sorting = PW_TestDataFactoryScheduling.shift()
                .withStart(Datetime.now().addHours(-2))
                .withEnd(Datetime.now().addHours(1))
                .put('PW_Location__c', places[0])
                .insertOne();
            PW_Event__c fair = PW_TestDataFactoryEvents.event().put('PW_Location__c', places[1]).insertOne();
            PW_IncidentDraftDto onShift = PW_IncidentsSafetyTestSupport.draft(sorting.Id);
            onShift.locationId = places[2];
            PW_IncidentDraftDto atEvent = PW_IncidentsSafetyTestSupport.draft(null);
            atEvent.eventId = fair.Id;
            atEvent.locationId = places[2];
            PW_IncidentDraftDto picked = PW_IncidentsSafetyTestSupport.draft(null);
            picked.locationId = places[2];
            PW_IncidentDraftDto wrongKind = PW_IncidentsSafetyTestSupport.draft(null);
            wrongKind.locationId = sorting.Id;
            PW_IIncidentsSafetyService safety = PW_IncidentsSafetyTestSupport.service();
            Test.startTest();
            for (PW_IncidentDraftDto draft : new List<PW_IncidentDraftDto>{ onShift, atEvent, picked }) {
                reported.add(safety.reportIncident(draft).incidentId);
            }
            try {
                safety.reportIncident(wrongKind);
            } catch (Exception error) {
                refusal = PW_IncidentsSafetyTestSupport.labelKeyOf(error);
            }
            Test.stopTest();
        }
        Map<Id, PW_Incident__c> saved = new Map<Id, PW_Incident__c>(
            [SELECT PW_Location__c FROM PW_Incident__c WHERE Id IN :reported WITH SYSTEM_MODE]
        );
        Assert.areEqual(places[0], saved.get(reported[0]).PW_Location__c, 'The shift\'s place wins');
        Assert.areEqual(places[1], saved.get(reported[1]).PW_Location__c, 'Then the event\'s place');
        Assert.areEqual(places[2], saved.get(reported[2]).PW_Location__c, 'Then the place the reporter picked');
        Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusal, 'A place that is not a Location is refused');
    }
}

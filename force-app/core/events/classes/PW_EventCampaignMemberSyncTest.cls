@IsTest(testFor='ApexClass:PW_EventCampaignMemberSync')
private class PW_EventCampaignMemberSyncTest {
    private static final Datetime DAY = Datetime.newInstance(Date.today().addDays(14), Time.newInstance(10, 0, 0, 0));

    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    /**
     * A Published event on a Campaign, published through the service so its member statuses are set.
     * @param campaignName the Campaign's name
     * @return the event with its Campaign
     */
    private static PW_Event__c publishedWithCampaign(String campaignName) {
        Campaign drive = (Campaign) new PW_TestDataFactoryEngine(Campaign.SObjectType)
            .setField('Name', campaignName)
            .insertRecords(1)[0];
        PW_Event__c event = PW_TestDataFactoryEvents.event()
            .withStart(DAY)
            .withEnd(DAY.addHours(3))
            .put('PW_Campaign__c', drive.Id)
            .insertOne();
        PW_TestDataFactoryEvents.ticketType().withEvent(event.Id).put('PW_Price__c', 0).insertOne();
        new PW_EventRegistrationSetupService().publishEvent(event.Id);
        return [SELECT Id, PW_Campaign__c FROM PW_Event__c WHERE Id = :event.Id WITH SYSTEM_MODE];
    }

    private static List<Id> register(Id eventId, List<Contact> people, List<String> statuses) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer index = 0; index < people.size(); index++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Registration__c.PW_Event__c => eventId,
                    PW_Registration__c.PW_Registrant__c => people[index].Id,
                    PW_Registration__c.PW_Status__c => statuses[Math.min(index, statuses.size() - 1)]
                }
            );
        }
        return new List<Id>(new Map<Id, SObject>(PW_TestDataFactoryEvents.registration().insertRows(rows)).keySet());
    }

    private static Map<Id, String> memberStatuses(Id campaignId) {
        Map<Id, String> statusByContact = new Map<Id, String>();
        for (CampaignMember member : [
            SELECT ContactId, Status
            FROM CampaignMember
            WHERE CampaignId = :campaignId
            WITH SYSTEM_MODE
            LIMIT 1000
        ]) {
            Assert.isFalse(statusByContact.containsKey(member.ContactId), 'One member per person');
            statusByContact.put(member.ContactId, member.Status);
        }
        return statusByContact;
    }

    @IsTest
    static void mirrorsRegistrationsOnEventsWithACampaign() {
        System.runAs(admin()) {
            PW_Event__c run = publishedWithCampaign('Spring Fun Run 2027');
            List<Contact> people = PW_TestDataFactoryPeople.contact().insertMany(4);
            List<Id> ids = register(
                run.Id,
                new List<Contact>{ people[0], people[1], people[2] },
                new List<String>{ 'Registered', 'Attended', 'Cancelled' }
            );
            PW_Event__c swap = PW_TestDataFactoryEvents.event().withStart(DAY).withEnd(DAY.addHours(2)).insertOne();
            ids.addAll(register(swap.Id, new List<Contact>{ people[3] }, new List<String>{ 'Registered' }));

            Test.startTest();
            Integer first = new PW_EventCampaignMemberSync().sync(ids);
            Integer again = new PW_EventCampaignMemberSync().sync(ids);
            Test.stopTest();

            Assert.areEqual(3, first, 'Three registrants are on an event with a Campaign');
            Assert.areEqual(3, again, 'Running it again answers the same');
            Map<Id, String> statuses = memberStatuses(run.PW_Campaign__c);
            Assert.areEqual(3, statuses.size(), 'No duplicate members');
            Assert.areEqual('Registered', statuses.get(people[0].Id), 'Ana is Registered');
            Assert.areEqual('Attended', statuses.get(people[1].Id), 'Ben is Attended');
            Assert.areEqual('Cancelled', statuses.get(people[2].Id), 'Cara is Cancelled');
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM CampaignMember WHERE ContactId = :people[3].Id WITH SYSTEM_MODE LIMIT 1],
                'Dev has no member: Book Swap has no Campaign'
            );
        }
    }

    @IsTest
    static void updatesAMemberWhenTheRegistrationChanges() {
        System.runAs(admin()) {
            PW_Event__c run = publishedWithCampaign('Spring Fun Run 2027');
            Contact ana = PW_TestDataFactoryPeople.contact().insertOne();
            List<Id> ids = register(run.Id, new List<Contact>{ ana }, new List<String>{ 'Waitlisted' });
            new PW_EventCampaignMemberSync().sync(ids);
            Database.update(new PW_Registration__c(Id = ids[0], PW_Status__c = 'No Show'), AccessLevel.SYSTEM_MODE);

            Test.startTest();
            Integer synced = new PW_EventCampaignMemberSync().sync(ids);
            Test.stopTest();

            Assert.areEqual(1, synced, 'One registrant');
            Assert.areEqual(
                'No Show',
                memberStatuses(run.PW_Campaign__c).get(ana.Id),
                'The member follows the registration'
            );
        }
    }

    @IsTest
    static void mirrorsTwoHundredRegistrationsInOneCall() {
        System.runAs(admin()) {
            PW_Event__c run = publishedWithCampaign('Spring Fun Run 2027');
            List<Contact> people = PW_TestDataFactoryPeople.contact().insertMany(200);
            List<Id> ids = register(run.Id, people, new List<String>{ 'Registered' });

            Test.startTest();
            Integer synced = new PW_EventCampaignMemberSync().sync(ids);
            Assert.isTrue(Limits.getQueries() <= 3, 'At most 3 queries');
            Assert.isTrue(Limits.getDmlStatements() <= 2, 'At most 2 saves');
            Assert.isTrue(Limits.getCpuTime() <= 1500, 'At most 1500 ms of CPU');
            Test.stopTest();

            Assert.areEqual(200, synced, 'Every registrant is mirrored');
            Assert.areEqual(200, memberStatuses(run.PW_Campaign__c).size(), 'The Campaign has 200 members');
        }
    }

    @IsTest
    static void refusesMoreThanTwoHundredRegistrations() {
        System.runAs(admin()) {
            PW_Event__c run = publishedWithCampaign('Spring Fun Run 2027');
            List<Contact> people = PW_TestDataFactoryPeople.contact().insertMany(201);
            List<Id> ids = register(run.Id, people, new List<String>{ 'Registered' });

            Test.startTest();
            try {
                new PW_EventCampaignMemberSync().sync(ids);
                Assert.fail('201 registrations are too many for one call');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Too_Many', error.getLabelKey(), 'Refused as too many');
            }
            Test.stopTest();

            Assert.areEqual(0, memberStatuses(run.PW_Campaign__c).size(), 'No member is created');
        }
    }

    @IsTest
    static void answersNothingForNoRegistrations() {
        System.runAs(admin()) {
            Assert.areEqual(0, new PW_EventCampaignMemberSync().sync(null), 'Nothing to sync');
            Assert.areEqual(
                0,
                new PW_EventRegistrationSetupService().syncCampaignMembers(new List<Id>{ null }),
                'The service passes the call on'
            );
        }
    }
}

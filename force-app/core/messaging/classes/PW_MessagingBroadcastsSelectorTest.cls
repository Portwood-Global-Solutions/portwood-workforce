/**
 * Tests for PW_MessagingBroadcastsSelector: each audience kind and the audience checks (MSG-007).
 */
@IsTest(testFor='ApexClass:PW_MessagingBroadcastsSelector')
private class PW_MessagingBroadcastsSelectorTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static PW_AudienceQueryDto audience(String kind, Id recordId) {
        PW_AudienceQueryDto query = new PW_AudienceQueryDto();
        query.kind = kind;
        query.recordId = recordId;
        return query;
    }

    private static Set<Id> reached(PW_AudienceQueryDto query) {
        PW_MessagingBroadcastsSelector.checkAudience(query, 2000);
        return new Map<Id, Contact>(new PW_MessagingBroadcastsSelector().selectAudience(query, Datetime.now(), 2000))
            .keySet();
    }

    @IsTest
    static void eachRosterReachesThePeopleOnIt() {
        List<Contact> people = PW_TestDataFactory.createContacts(3);
        PW_Program__c foodBank = PW_TestDataFactoryPrograms.program().insertOne();
        PW_Role__c sorter = PW_TestDataFactoryPrograms.role().withProgram(foodBank.Id).insertOne();
        PW_Shift__c saturday = PW_TestDataFactoryScheduling.shift()
            .withRole(sorter.Id)
            .withStart(Datetime.now().addDays(2))
            .withEnd(Datetime.now().addDays(2).addHours(3))
            .insertOne();
        PW_TestDataFactoryScheduling.assignment()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Assignment__c.PW_Shift__c => saturday.Id,
                        PW_Assignment__c.PW_Contact__c => people[0].Id,
                        PW_Assignment__c.PW_Status__c => 'Confirmed'
                    },
                    new Map<SObjectField, Object>{
                        PW_Assignment__c.PW_Shift__c => saturday.Id,
                        PW_Assignment__c.PW_Contact__c => people[1].Id,
                        PW_Assignment__c.PW_Status__c => 'Cancelled'
                    }
                }
            );
        PW_Event__c gala = PW_TestDataFactoryEvents.event()
            .withStart(Datetime.now().addDays(5))
            .withEnd(Datetime.now().addDays(5).addHours(2))
            .insertOne();
        PW_TestDataFactoryEvents.registration()
            .withEvent(gala.Id)
            .withRegistrant(people[2].Id)
            .withStatus('Registered')
            .insertOne();
        PW_AudienceQueryDto named = audience('Contacts', null);
        named.contactIds = new List<Id>{ people[1].Id };
        System.runAs(runner()) {
            Set<Id> booked = new Set<Id>{ people[0].Id };
            Assert.areEqual(booked, reached(audience('Shift', saturday.Id)), 'The shift roster, not cancellations');
            Assert.areEqual(booked, reached(audience('Role', sorter.Id)), 'Upcoming shifts of the role');
            Assert.areEqual(booked, reached(audience('Program', foodBank.Id)), 'Upcoming shifts of the program');
            Assert.areEqual(new Set<Id>{ people[2].Id }, reached(audience('Event', gala.Id)), 'The registrants');
            Assert.areEqual(new Set<Id>{ people[1].Id }, reached(named), 'The people named');
        }
    }

    @IsTest
    static void skipsPeopleByTheirEmailChoices() {
        Contact open = new Contact(HasOptedOutOfEmail = false, PW_Email_Opt_In__c = false);
        Contact portalOnly = new Contact(PW_Preferred_Channel__c = 'Portal Only', PW_Email_Opt_In__c = true);
        Contact optedOut = new Contact(HasOptedOutOfEmail = true, PW_Email_Opt_In__c = true);
        System.runAs(runner()) {
            Assert.isFalse(
                PW_MessagingBroadcastsSelector.skips(open, 'Operational'),
                'Operational reaches everyone else'
            );
            Assert.isTrue(PW_MessagingBroadcastsSelector.skips(open, 'News'), 'News needs the opt-in');
            Assert.isTrue(PW_MessagingBroadcastsSelector.skips(portalOnly, 'Operational'), 'Portal Only');
            Assert.isTrue(PW_MessagingBroadcastsSelector.skips(optedOut, 'Operational'), 'Email Opt Out');
        }
    }

    @IsTest
    static void aListOfPeopleHasALimit() {
        PW_AudienceQueryDto tooMany = audience('Contacts', null);
        tooMany.contactIds = new List<Id>();
        Id someone = Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001';
        for (Integer i = 0; i < 3; i++) {
            tooMany.contactIds.add(someone);
        }
        System.runAs(runner()) {
            try {
                PW_MessagingBroadcastsSelector.checkAudience(tooMany, 2);
                Assert.fail('Three people is over a limit of two');
            } catch (PW_Exception error) {
                Assert.areEqual(PW_Exception.LABEL_VALIDATION, error.getLabelKey(), 'Refused');
            }
        }
    }
}

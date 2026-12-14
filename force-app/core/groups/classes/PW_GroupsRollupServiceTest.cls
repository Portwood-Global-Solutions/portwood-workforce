@IsTest(testFor='ApexClass:PW_GroupsRollupService, ApexClass:PW_GroupsRollupSelector, ApexClass:PW_GroupsRollupSystem')
private class PW_GroupsRollupServiceTest {
    private static final PW_IGroupsRollupService SERVICE = PW_GroupsServices.rollup();

    // The roll-up runs as whoever scheduled the job: a Portwood admin.
    private static User admin() {
        return PW_TestDataFactory.createUser('System Administrator', new List<String>{ 'PW_Admin' });
    }

    private static List<Contact> peopleWithHours(List<Decimal> hours) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Decimal each : hours) {
            rows.add(
                new Map<SObjectField, Object>{ Contact.LastName => 'Member', Contact.PW_Hours_This_Year__c => each }
            );
        }
        return PW_TestDataFactory.createContacts(rows);
    }

    private static List<PW_Volunteer_Group__c> groupsNamed(String name, Integer howMany) {
        return PW_TestDataFactoryPeople.volunteerGroup().put('Name', name).insertMany(howMany);
    }

    // Puts every person in every group as a Member.
    private static void join(List<PW_Volunteer_Group__c> groups, List<Contact> people) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (PW_Volunteer_Group__c each : groups) {
            for (Contact person : people) {
                rows.add(
                    new Map<SObjectField, Object>{
                        PW_Group_Member__c.PW_Volunteer_Group__c => each.Id,
                        PW_Group_Member__c.PW_Contact__c => person.Id,
                        PW_Group_Member__c.PW_Member_Type__c => 'Member'
                    }
                );
            }
        }
        PW_TestDataFactoryPeople.groupMember().insertRows(rows);
    }

    private static Map<Id, Decimal> hoursOf(List<PW_Volunteer_Group__c> groups) {
        Map<Id, Decimal> hours = new Map<Id, Decimal>();
        Set<Id> groupIds = new Map<Id, PW_Volunteer_Group__c>(groups).keySet();
        for (PW_Volunteer_Group__c each : [
            SELECT Id, PW_Hours_This_Year__c
            FROM PW_Volunteer_Group__c
            WHERE Id IN :groupIds
            WITH SYSTEM_MODE
        ]) {
            hours.put(each.Id, each.PW_Hours_This_Year__c);
        }
        return hours;
    }

    @IsTest
    static void addsUpMembersHoursAndSavesOnlyChangedGroups() {
        System.runAs(admin()) {
            PW_Volunteer_Group__c acme = groupsNamed('Acme Team', 1)[0];
            join(new List<PW_Volunteer_Group__c>{ acme }, peopleWithHours(new List<Decimal>{ 10, 5.5, null }));
            PW_Volunteer_Group__c bookClub = groupsNamed('Book Club', 1)[0];
            PW_Volunteer_Group__c steady = PW_TestDataFactoryPeople.volunteerGroup()
                .put('Name', 'Steady Crew')
                .put('PW_Hours_This_Year__c', 3)
                .insertMany(1)[0];
            join(new List<PW_Volunteer_Group__c>{ steady }, peopleWithHours(new List<Decimal>{ 3 }));
            List<PW_Volunteer_Group__c> groups = new List<PW_Volunteer_Group__c>{ acme, bookClub, steady };

            Test.startTest();
            Integer changed = SERVICE.recalculateGroupHours(new List<Id>{ acme.Id, bookClub.Id, steady.Id });
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Integer rows = Limits.getQueryRows();
            Test.stopTest();

            Map<Id, Decimal> hours = hoursOf(groups);
            Assert.areEqual(15.5, hours.get(acme.Id), 'Acme adds up 10 and 5.5, and blank counts as 0');
            Assert.areEqual(0, hours.get(bookClub.Id), 'A group with no members gets 0');
            Assert.areEqual(3, hours.get(steady.Id), 'A group already up to date keeps its hours');
            Assert.areEqual(2, changed, 'Only Acme and Book Club changed');
            Assert.isTrue(queries <= 2, 'recalculateGroupHours should stay within 2 SOQL queries: ' + queries);
            Assert.isTrue(statements <= 1, 'recalculateGroupHours should stay within 1 DML statement: ' + statements);
            Assert.isTrue(cpu <= 2000, 'recalculateGroupHours should stay within 2000 ms of CPU: ' + cpu);
            Assert.isTrue(rows <= 10000, 'recalculateGroupHours should stay within 10000 rows: ' + rows);
            Assert.areEqual(0, SERVICE.recalculateGroupHours(new List<Id>{ acme.Id }), 'A second run changes nothing');
            Assert.areEqual(0, SERVICE.recalculateGroupHours(new List<Id>()), 'No groups change nothing');
            Assert.areEqual(0, SERVICE.recalculateGroupHours(null), 'No list changes nothing');
        }
    }

    @IsTest
    static void aMemberWhoLeftNoLongerCounts() {
        System.runAs(admin()) {
            PW_Volunteer_Group__c team = groupsNamed('Harbor Crew', 1)[0];
            join(new List<PW_Volunteer_Group__c>{ team }, peopleWithHours(new List<Decimal>{ 4, 6 }));
            SERVICE.recalculateGroupHours(new List<Id>{ team.Id });
            Assert.areEqual(10, hoursOf(new List<PW_Volunteer_Group__c>{ team }).get(team.Id), 'Both members count');

            PW_Group_Member__c leaving = [
                SELECT Id
                FROM PW_Group_Member__c
                WHERE PW_Volunteer_Group__c = :team.Id AND PW_Contact__r.PW_Hours_This_Year__c = 4
                WITH SYSTEM_MODE
            ];
            Database.delete(leaving);
            Integer changed = SERVICE.recalculateGroupHours(new List<Id>{ team.Id });

            Assert.areEqual(1, changed, 'The group changed');
            Assert.areEqual(
                6,
                hoursOf(new List<PW_Volunteer_Group__c>{ team }).get(team.Id),
                'Only the member left counts'
            );
        }
    }

    @IsTest
    static void addsUp200GroupsOfFiveInOneCall() {
        System.runAs(admin()) {
            List<PW_Volunteer_Group__c> groups = groupsNamed('Bulk Group', 200);
            join(groups, peopleWithHours(new List<Decimal>{ 1, 2, 3, 4, null }));
            List<Id> groupIds = new List<Id>(new Map<Id, PW_Volunteer_Group__c>(groups).keySet());

            Test.startTest();
            Integer changed = SERVICE.recalculateGroupHours(groupIds);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Integer rows = Limits.getQueryRows();
            Test.stopTest();

            Assert.areEqual(200, changed, 'All 200 groups changed');
            for (Decimal hours : hoursOf(groups).values()) {
                Assert.areEqual(10, hours, 'Each group adds up its five members');
            }
            Assert.isTrue(queries <= 2, 'recalculateGroupHours should stay within 2 SOQL queries: ' + queries);
            Assert.isTrue(statements <= 1, 'recalculateGroupHours should stay within 1 DML statement: ' + statements);
            Assert.isTrue(cpu <= 2000, 'recalculateGroupHours should stay within 2000 ms of CPU: ' + cpu);
            Assert.isTrue(rows <= 10000, 'recalculateGroupHours should stay within 10000 rows: ' + rows);
        }
    }

    @IsTest
    static void refusesMoreThan200GroupsAndChangesNothing() {
        System.runAs(admin()) {
            PW_Volunteer_Group__c team = groupsNamed('Harbor Crew', 1)[0];
            join(new List<PW_Volunteer_Group__c>{ team }, peopleWithHours(new List<Decimal>{ 4 }));
            List<Id> groupIds = new List<Id>{ team.Id };
            String prefix = PW_Volunteer_Group__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
                .getKeyPrefix();
            for (Integer index = 0; index < 200; index++) {
                groupIds.add(Id.valueOf(prefix + String.valueOf(index).leftPad(12, '0')));
            }

            String refusal;
            try {
                SERVICE.recalculateGroupHours(groupIds);
            } catch (PW_Exception error) {
                refusal = error.getLabelKey();
            }

            Assert.areEqual('PW_Error_Too_Many', refusal, '201 groups should be refused');
            Assert.isNull(hoursOf(new List<PW_Volunteer_Group__c>{ team }).get(team.Id), 'No group should change');
        }
    }
}

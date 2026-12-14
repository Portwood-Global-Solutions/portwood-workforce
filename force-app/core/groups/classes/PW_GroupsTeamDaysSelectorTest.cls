@IsTest(testFor='ApexClass:PW_GroupsTeamDaysSelector')
private class PW_GroupsTeamDaysSelectorTest {
    private static final PW_GroupsTeamDaysSelector SELECTOR = new PW_GroupsTeamDaysSelector();

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    @IsTest
    static void readsRequestsByIdAndStatus() {
        System.runAs(coordinator()) {
            PW_Team_Day_Request__c acme = PW_TestDataFactoryPartners.teamDayRequest()
                .put('PW_Status__c', 'New')
                .insertOne();
            PW_TestDataFactoryPartners.teamDayRequest().put('PW_Status__c', 'Declined').insertOne();
            Assert.areEqual(acme.Id, SELECTOR.requestById(acme.Id).Id, 'Reads one request');
            Assert.areEqual(1, SELECTOR.requestsWithStatuses(new Set<String>{ 'New' }).size(), 'Reads by status');
            Database.delete(acme, AccessLevel.USER_MODE);
            Assert.isNull(SELECTOR.requestById(acme.Id), 'A removed request is not found');
        }
    }

    @IsTest
    static void readsClosedDatesForEveryLocationOrTheProgram() {
        System.runAs(coordinator()) {
            PW_Program__c food = PW_TestDataFactoryPrograms.program().insertOne();
            PW_Program__c other = PW_TestDataFactoryPrograms.program().insertOne();
            PW_Location__c hall = PW_TestDataFactoryPrograms.location().insertOne();
            Date day = Date.today().addDays(10);
            PW_TestDataFactoryPrograms.closedDate().put('PW_Date__c', day).insertOne();
            PW_TestDataFactoryPrograms.closedDate().put('PW_Date__c', day).put('PW_Program__c', food.Id).insertOne();
            PW_TestDataFactoryPrograms.closedDate().put('PW_Date__c', day).put('PW_Program__c', other.Id).insertOne();
            PW_TestDataFactoryPrograms.closedDate().put('PW_Date__c', day).put('PW_Location__c', hall.Id).insertOne();
            PW_TestDataFactoryPrograms.closedDate().put('PW_Date__c', day.addDays(5)).insertOne();
            Assert.areEqual(
                2,
                SELECTOR.closedDatesBetween(day, day, new Set<Id>{ food.Id }).size(),
                'Reads the all-locations day and the program day, not other programs or one location'
            );
        }
    }

    @IsTest
    static void readsRolesCompaniesAndTeams() {
        System.runAs(coordinator()) {
            PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
            PW_Program__c other = PW_TestDataFactoryPrograms.program().insertOne();
            Assert.isNotNull(SELECTOR.roleInProgram(role.Id, role.PW_Program__c), 'The role is in its program');
            Assert.isNull(SELECTOR.roleInProgram(role.Id, other.Id), 'The role is not in another program');

            Account acme = PW_TestDataFactory.account().put('Name', 'Acme Logistics').insertOne();
            Assert.areEqual(1, SELECTOR.companyAccounts(null, 'Acme Logistics').size(), 'Finds the company by name');
            Assert.isNull(SELECTOR.companyTeam(acme.Id), 'No team yet');
            PW_TestDataFactoryPeople.volunteerGroup()
                .put('PW_Group_Type__c', 'Company Team')
                .put('PW_Account__c', acme.Id)
                .insertOne();
            Assert.isNotNull(SELECTOR.companyTeam(acme.Id), 'Finds the Company Team');
            Assert.areEqual(1, SELECTOR.partners(new Set<Id>{ acme.Id }).size(), 'Reads the partner Account');
        }
    }

    @IsTest
    static void sumsOnlyApprovedHoursOfCorporatePartners() {
        System.runAs(coordinator()) {
            Account acme = PW_TestDataFactory.account().put('PW_Is_Corporate_Partner__c', true).insertOne();
            Contact pat = PW_TestDataFactory.contact().put('AccountId', acme.Id).insertOne();
            Date day = Date.today().addDays(-2);
            PW_TestDataFactoryScheduling.timeEntry()
                .withContact(pat.Id)
                .withDate(day)
                .withHours(4)
                .withStatus('Approved')
                .insertOne();
            PW_TestDataFactoryScheduling.timeEntry()
                .withContact(pat.Id)
                .withDate(day)
                .withHours(5)
                .withStatus('Pending')
                .insertOne();
            List<AggregateResult> rows = SELECTOR.timeEntryHours(day, day);
            Assert.areEqual(1, rows.size(), 'One row per person');
            Assert.areEqual(4, (Decimal) rows[0].get('hours'), 'Only approved hours');

            Datetime starts = Datetime.now().addDays(-2);
            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
                .put('PW_Start__c', starts)
                .put('PW_End__c', starts.addHours(3))
                .insertOne();
            PW_TestDataFactoryScheduling.assignment()
                .withShift(shift.Id)
                .withContact(pat.Id)
                .withHours(3)
                .withHoursStatus('Approved')
                .insertOne();
            List<AggregateResult> shiftRows = SELECTOR.assignmentHours(starts.addHours(-1), starts.addHours(1));
            Assert.areEqual(3, (Decimal) shiftRows[0].get('hours'), 'Approved shift hours');
        }
    }
}

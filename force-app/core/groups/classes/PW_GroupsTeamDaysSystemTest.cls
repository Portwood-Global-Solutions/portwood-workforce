@IsTest(testFor='ApexClass:PW_GroupsTeamDaysSystem')
private class PW_GroupsTeamDaysSystemTest {
    private static final String PAT = 'pat.morgan@example.com';

    // A user with no Portwood access, like the site guest user.
    private static User guest() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    @IsTest
    static void onlyOneContactWithTheEmailIsFoundEvenForAGuest() {
        Contact patContact = PW_TestDataFactory.contact().put('Email', PAT).insertOne();
        PW_TestDataFactory.contact().put('Email', 'shared@example.com').insertMany(2);
        System.runAs(guest()) {
            Assert.areEqual(patContact.Id, PW_GroupsTeamDaysSystem.onlyContactWithEmail(PAT), 'One match is found');
            Assert.isNull(PW_GroupsTeamDaysSystem.onlyContactWithEmail('shared@example.com'), 'Two matches find none');
            Assert.isNull(PW_GroupsTeamDaysSystem.onlyContactWithEmail('nobody@example.com'), 'No match finds none');
        }
    }

    @IsTest
    static void aGuestSavesARequest() {
        PW_Team_Day_Request__c saved;
        System.runAs(guest()) {
            saved = PW_GroupsTeamDaysSystem.saveRequest(
                new PW_Team_Day_Request__c(
                    PW_Company_Name__c = 'Acme Logistics',
                    PW_Headcount__c = 12,
                    PW_Status__c = 'New'
                )
            );
        }
        Assert.isNotNull(saved.Id, 'The request is saved');
        Assert.areEqual(
            'Acme Logistics',
            [SELECT PW_Company_Name__c FROM PW_Team_Day_Request__c WHERE Id = :saved.Id].PW_Company_Name__c,
            'The saved request has the company name'
        );
    }
}

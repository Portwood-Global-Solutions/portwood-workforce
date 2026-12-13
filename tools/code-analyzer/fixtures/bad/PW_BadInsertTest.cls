@IsTest
private class PW_BadInsertTest {
    @TestSetup
    static void makeData() {
        insert new Account(Name = 'Direct insert');
    }

    @IsTest
    static void usesDatabaseMethods() {
        List<Contact> people = new List<Contact>{ new Contact(LastName = 'One') };
        Database.insert(people, AccessLevel.USER_MODE);
        Database.upsert(people, Contact.Id, false);
        upsert people;
        List<SObject> loaded = Test.loadData(Account.SObjectType, 'Accounts');
        Assert.isFalse(loaded.isEmpty(), 'Loaded');
    }

    private class Helper {
        void save(Account record) {
            insert record;
        }
    }
}

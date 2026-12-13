@IsTest
private class PW_GoodTest {
    @IsTest
    static void usesTheFactory() {
        List<Contact> people = PW_TestDataFactory.createContacts(200);
        people[0].LastName = 'Changed';
        update people;
        delete people[1];
        Assert.areEqual(200, people.size(), 'The factory made 200 Contacts');
    }
}

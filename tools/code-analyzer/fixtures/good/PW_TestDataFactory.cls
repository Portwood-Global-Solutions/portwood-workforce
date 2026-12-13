@IsTest
public class PW_TestDataFactory {
    public static List<Contact> createContacts(Integer count) {
        List<Contact> records = new List<Contact>();
        for (Integer i = 0; i < count; i++) {
            records.add(new Contact(LastName = 'Person ' + i));
        }
        insert records;
        Database.insert(new Account(Name = 'Also allowed'), AccessLevel.SYSTEM_MODE);
        return records;
    }
}

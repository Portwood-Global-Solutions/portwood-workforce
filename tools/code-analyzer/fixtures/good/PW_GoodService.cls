public with sharing class PW_GoodService {
    // Production code may insert; only test classes must use the factory.
    public static void save(List<Account> records) {
        Database.insert(records, AccessLevel.USER_MODE);
        insert new Contact(LastName = 'Service');
    }
}

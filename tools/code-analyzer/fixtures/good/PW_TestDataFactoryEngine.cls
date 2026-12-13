@IsTest
public class PW_TestDataFactoryEngine {
    public static List<SObject> save(List<SObject> records) {
        Database.insert(records, AccessLevel.SYSTEM_MODE);
        return records;
    }
}

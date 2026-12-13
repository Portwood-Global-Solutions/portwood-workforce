/**
 * Tests for PW_ImportV4sSelector: dynamic counts and reads in user mode, and refusing anything
 * that is not a plain API name.
 */
@IsTest(testFor='ApexClass:PW_ImportV4sSelector')
private class PW_ImportV4sSelectorTest {
    @IsTest
    static void countsAndReadsInUserMode() {
        User staff = PW_TestDataFactory.createUser('Standard User', new List<String>{ 'PW_Admin' });
        System.runAs(staff) {
            PW_TestDataFactory.contact().insertMany(5);
            PW_ImportV4sSelector selector = new PW_ImportV4sSelector();
            Assert.areEqual(5, selector.countRecords('Contact', null), 'Every Contact is counted');
            Assert.areEqual(5, selector.countRecords('Contact', 'Email'), 'Contacts with an email are counted');
            List<SObject> records = selector.selectRecords('Contact', new List<String>{ 'LastName' }, 3);
            Assert.areEqual(3, records.size(), 'The row limit is kept');
            Assert.isNotNull(records[0].get('LastName'), 'The asked-for field is read');
        }
    }

    @IsTest
    static void refusesAnythingButAnApiName() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PW_ImportV4sSelector selector = new PW_ImportV4sSelector();
            for (String bad : new List<String>{ null, 'Contact WHERE Id != null', 'Name, (SELECT Id FROM Cases)' }) {
                try {
                    selector.selectRecords('Contact', new List<String>{ bad }, 1);
                    Assert.fail('Not an API name: ' + bad);
                } catch (PW_Exception error) {
                    Assert.areEqual(PW_Exception.LABEL_VALIDATION, error.getLabelKey(), 'The name is refused');
                }
            }
            try {
                selector.countRecords('Contact; DELETE', null);
                Assert.fail('Not an API name');
            } catch (PW_Exception error) {
                Assert.areEqual(PW_Exception.LABEL_VALIDATION, error.getLabelKey(), 'The object name is refused');
            }
        }
    }
}

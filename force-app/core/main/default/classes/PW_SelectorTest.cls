/**
 * Tests for PW_Selector through a small Contact selector.
 */
@IsTest(testFor='ApexClass:PW_Selector')
private class PW_SelectorTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void selectsTwoHundredRecordsById() {
        System.runAs(runner()) {
            List<Contact> contacts = PW_TestDataFactory.createContacts(200);
            Set<Id> ids = new Map<Id, Contact>(contacts).keySet();
            List<SObject> found = new ContactSelector().selectById(ids);
            Assert.areEqual(200, found.size(), 'Every Contact is returned');
            Assert.isNotNull(((Contact) found[0]).Email, 'Listed fields are selected');
            Assert.areEqual(1, Limits.getQueries(), 'Two hundred records take one query');
        }
    }

    @IsTest
    static void emptyIdsReturnNothingWithoutAQuery() {
        System.runAs(runner()) {
            Assert.isTrue(new ContactSelector().selectById(new Set<Id>()).isEmpty(), 'No Ids, no records');
            Assert.isTrue(new ContactSelector().selectById(null).isEmpty(), 'Null Ids, no records');
            Assert.areEqual(0, Limits.getQueries(), 'No query runs');
        }
    }

    @IsTest
    static void conditionsLimitsAndCounts() {
        System.runAs(runner()) {
            List<Contact> contacts = PW_TestDataFactory.createContacts(5);
            ContactSelector selector = new ContactSelector();
            String email = contacts[0].Email;
            Assert.areEqual(1, selector.byEmail(email).size(), 'A bound condition finds one Contact');
            Assert.areEqual(3, selector.firstRows(3).size(), 'The row limit applies');
            Assert.areEqual(5, selector.countAll(), 'Count matches');
            Database.QueryLocator locator = selector.locatorAll();
            Assert.isTrue(locator.getQuery().contains('ORDER BY LastName ASC'), 'The locator uses the selector order');
        }
    }

    @IsTest
    static void buildQueryListsIdOnceAndOrders() {
        System.runAs(runner()) {
            String soql = ((PW_Selector) new ContactSelector()).buildQuery('Id != NULL', 10);
            Assert.areEqual(
                'SELECT Id, LastName, Email FROM Contact WHERE Id != NULL ORDER BY LastName ASC LIMIT 10',
                soql,
                'Fields, object, condition, order, and limit are assembled'
            );
            Assert.isTrue(
                ((PW_Selector) new DefaultOrderSelector()).buildQuery('Id != NULL', null).endsWith('ORDER BY Id ASC'),
                'Default order is Id'
            );
        }
    }

    @IsTest
    static void refusesQuotedOrBlankConditions() {
        System.runAs(runner()) {
            for (String condition : new List<String>{ 'Email = \'x@example.org\'', '', null }) {
                try {
                    ((PW_Selector) new ContactSelector()).buildQuery(condition, null);
                    Assert.fail('The condition must be refused: ' + condition);
                } catch (PW_Exception error) {
                    Assert.isTrue(error.getMessage().contains('condition'), 'The message names the condition');
                }
            }
        }
    }

    /**
     * Contact selector used by the tests.
     */
    private inherited sharing class ContactSelector extends PW_Selector {
        protected override Schema.SObjectType getSObjectType() {
            return Contact.SObjectType;
        }

        protected override List<Schema.SObjectField> getFields() {
            return new List<Schema.SObjectField>{ Contact.Id, Contact.LastName, Contact.Email };
        }

        protected override String getOrderBy() {
            return 'LastName ASC';
        }

        private List<SObject> byEmail(String email) {
            return queryWhere('Email = :email', new Map<String, Object>{ 'email' => email });
        }

        private List<SObject> firstRows(Integer rows) {
            return queryWhere('Id != NULL', null, rows);
        }

        private Integer countAll() {
            return countWhere('Id != NULL', null);
        }

        private Database.QueryLocator locatorAll() {
            return locatorWhere('Id != NULL', null);
        }
    }

    /**
     * Selector that keeps the default order.
     */
    private inherited sharing class DefaultOrderSelector extends PW_Selector {
        protected override Schema.SObjectType getSObjectType() {
            return Account.SObjectType;
        }

        protected override List<Schema.SObjectField> getFields() {
            return new List<Schema.SObjectField>{ Account.Name };
        }
    }
}

# Red-team test template: a lookup's parent fields (RT-45)

A user-mode query answers a lookup's parent fields, such as `PW_Contact__r.Name`, even when the caller
cannot open that parent. Sharing filters the records of the object queried and of its child
subqueries, not the records its lookups point at. PRV-021's tests proved it for Contact names
(docs/security/m0-red-team.md, RT-45).

The rule (SECURITY.md, User mode): an operation shows a parent's fields only for parents
`PW_ReadableRecords.readable(Set<Id>)` (PLT-019) says the caller can read. Otherwise the field is
blank, and the row itself still comes back. Master-detail parents, objects whose org-wide default is
Read, and User lookups need no check. Never decide it with `UserRecordAccess`: PLC-006 found that
`HasReadAccess` is true for a record a restriction rule hides (A52).

Copy this test for each operation RT-45 lists against your card. Put it beside the service's other
tests, name it for the service, and keep both methods:

- `rtAHiddenParentShowsNoName` proves the operation's answer, and fails until the operation calls the
  helper.
- `platformStillAnswersHiddenParentFields` proves the platform behavior the rule exists for. If
  Salesforce ever stops answering hidden parents' fields, this method fails: tell the conductor, so
  RT-45 is looked at again. Do not delete it. Its second assertion settles whether a parent field
  other than Name (here Email) also comes back. Report what it shows the first time it runs.

```apex
/**
 * RT-45: <Service>.<operation> shows a lookup parent's fields only for parents the caller can read.
 * Records come from PW_TestDataFactory. The coordinator owns the child rows; an admin owns the hidden
 * Contact and shares it with no one.
 */
@IsTest(testFor='ApexClass:PW_<Service><Part>Service, ApexClass:PW_ReadableRecords')
private class PW_<Service><Part>LookupNamesTest {
    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static Contact person(String lastName) {
        return PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{
                new Map<SObjectField, Object>{ Contact.LastName => lastName, Contact.Email => lastName.toLowerCase() + '@example.org' }
            }
        )[0];
    }

    @IsTest
    static void rtAHiddenParentShowsNoName() {
        User casey = coordinator();
        // Made as the test's admin and shared with no one, so Casey cannot open it.
        Contact hidden = person('Hidden');
        // Give Casey Read on this one the way the product does (a share, or Casey as owner).
        Contact shown = person('Ruiz');
        // Child rows Casey can read: one points at each Contact. Use the card's own object and factory.
        List<SObject> rows = /* PW_TestDataFactory.<child>() ... for hidden.Id and shown.Id, owned by casey */ null;

        System.runAs(casey) {
            List<Object> answer = /* PW_<Service>Services.<part>().<operation>(...) */ null;
            Assert.areEqual(2, answer.size(), 'Both rows come back');
            // Assert the hidden row's name field is blank and the shown row's is 'Ruiz'.
        }
    }

    @IsTest
    static void platformStillAnswersHiddenParentFields() {
        User casey = coordinator();
        Contact hidden = person('Hidden');
        // One child row Casey can read, pointing at the hidden Contact (as above).
        System.runAs(casey) {
            Assert.areEqual(0, [SELECT COUNT() FROM Contact WHERE Id = :hidden.Id WITH USER_MODE], 'Casey cannot open the Contact');
            // SObject row = Database.queryWithBinds('SELECT PW_Contact__r.Name, PW_Contact__r.Email FROM <child> WHERE ...', binds, AccessLevel.USER_MODE)[0];
            // Assert.isNotNull(row.getSObject('PW_Contact__r')?.get('Name'), 'RT-45: user mode still answers a hidden parent name');
            // Record, do not assert, whether Email comes back: System.debug is not allowed, so assert what you find and say so to the conductor.
        }
    }
}
```

Budget: the helper costs one query per parent object type in each answer. If the operation's contract
has no room, ask the planner to raise its budget; never skip the check.

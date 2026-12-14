/**
 * Tests for PW_ProviderSlotsGuard and the PW_BackgroundCheckGuard trigger: a person's direct change
 * to a check's Status or Person, or a check saved by hand in a later status, is refused with
 * PW_Error_Prv_Portwood_Only; Portwood code with the guard on saves; the guard reads nothing and
 * no trigger setting switches it off.
 */
@IsTest(testFor='ApexClass:PW_ProviderSlotsGuard, ApexTrigger:PW_BackgroundCheckGuard')
private class PW_ProviderSlotsGuardTest {
    private static final String REQUESTED = 'Requested';

    private static User officer() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Safety_Officer' });
    }

    private static User admin() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' });
    }

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static String portwoodOnly() {
        return PW_Exception.labelText(PW_ProviderSlotsGuard.LABEL_PORTWOOD_ONLY);
    }

    // Checks as Portwood code saves them: with the guard on.
    private static List<PW_Background_Check__c> requested(Integer count, User owner) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < count; i++) {
            rows.add(new Map<SObjectField, Object>{ PW_Background_Check__c.PW_Status__c => REQUESTED });
        }
        List<PW_Background_Check__c> saved;
        PW_ProviderSlotsGuard.turnOn();
        try {
            System.runAs(owner) {
                saved = PW_TestDataFactoryProviderSlots.backgroundCheck().insertRows(rows);
            }
        } finally {
            PW_ProviderSlotsGuard.turnOff();
        }
        return saved;
    }

    private static List<String> errorsOf(List<Database.SaveResult> results) {
        List<String> errors = new List<String>();
        for (Database.SaveResult result : results) {
            errors.add(result.isSuccess() ? null : result.getErrors()[0].getMessage());
        }
        return errors;
    }

    // Saves Status Clear, then a new Person, straight to the check as the user.
    private static List<String> directChangesBy(User person, PW_Background_Check__c check, Id otherContact) {
        List<String> errors;
        System.runAs(person) {
            errors = errorsOf(
                Database.update(
                    new List<PW_Background_Check__c>{
                        new PW_Background_Check__c(Id = check.Id, PW_Status__c = 'Clear')
                    },
                    false,
                    AccessLevel.USER_MODE
                )
            );
            errors.addAll(
                errorsOf(
                    Database.update(
                        new List<PW_Background_Check__c>{
                            new PW_Background_Check__c(Id = check.Id, PW_Contact__c = otherContact)
                        },
                        false,
                        AccessLevel.USER_MODE
                    )
                )
            );
        }
        return errors;
    }

    @IsTest
    static void aSafetyOfficerOrAdminCannotChangeStatusOrPersonStraightToTheRecord() {
        User safety = officer();
        User owner = admin();
        PW_Background_Check__c check = requested(1, safety)[0];
        Id ava;
        System.runAs(safety) {
            ava = PW_TestDataFactory.createContacts(1)[0].Id;
        }
        Test.startTest();
        List<String> bySafety = directChangesBy(safety, check, ava);
        List<String> byAdmin = directChangesBy(owner, check, ava);
        Test.stopTest();
        for (String error : bySafety) {
            Assert.areEqual(portwoodOnly(), error, 'The safety officer is refused');
        }
        for (String error : byAdmin) {
            Assert.areEqual(portwoodOnly(), error, 'The admin is refused');
        }
        PW_Background_Check__c saved = [
            SELECT PW_Status__c, PW_Contact__c
            FROM PW_Background_Check__c
            WHERE Id = :check.Id
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(REQUESTED, saved.PW_Status__c, 'Status unchanged');
        Assert.areEqual(check.PW_Contact__c, saved.PW_Contact__c, 'Person unchanged');
    }

    @IsTest
    static void aCheckSavedByHandStartsAtConsentNeeded() {
        User safety = officer();
        String refusal;
        PW_Background_Check__c waiting;
        System.runAs(safety) {
            Test.startTest();
            try {
                // As a person would save it by hand: the factory leaves the guard off for this insert (A40).
                PW_TestDataFactoryProviderSlots.backgroundCheck()
                    .unguarded()
                    .insertRows(
                        new List<Map<SObjectField, Object>>{
                            new Map<SObjectField, Object>{ PW_Background_Check__c.PW_Status__c => 'Clear' }
                        }
                    );
            } catch (DmlException error) {
                refusal = error.getDmlMessage(0);
            }
            waiting = PW_TestDataFactoryProviderSlots.backgroundCheck().insertMany(1)[0];
            Test.stopTest();
        }
        Assert.areEqual(portwoodOnly(), refusal, 'A new check in a later status is refused');
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM PW_Background_Check__c WITH SYSTEM_MODE],
            'Only the check that starts at Consent Needed is saved'
        );
        Assert.areEqual(
            'Consent Needed',
            [SELECT PW_Status__c FROM PW_Background_Check__c WHERE Id = :waiting.Id WITH SYSTEM_MODE].PW_Status__c,
            'It starts at Consent Needed'
        );
    }

    @IsTest
    static void portwoodCodeChangesStatusWithTheGuardOn() {
        PW_Background_Check__c check = requested(1, runner())[0];
        Boolean onDuringSave;
        System.runAs(runner()) {
            Test.startTest();
            PW_ProviderSlotsGuard.turnOn();
            try {
                onDuringSave = PW_ProviderSlotsGuard.isOn();
                Database.update(
                    new PW_Background_Check__c(Id = check.Id, PW_Status__c = 'Clear'),
                    AccessLevel.SYSTEM_MODE
                );
            } finally {
                PW_ProviderSlotsGuard.turnOff();
            }
            Test.stopTest();
        }
        Assert.isTrue(onDuringSave, 'On during the save');
        Assert.isFalse(PW_ProviderSlotsGuard.isOn(), 'Off again after it');
        Assert.areEqual(
            'Clear',
            [SELECT PW_Status__c FROM PW_Background_Check__c WHERE Id = :check.Id WITH SYSTEM_MODE].PW_Status__c,
            'Portwood code saved the status'
        );
    }

    @IsTest
    static void nestedSavesKeepTheGuardOnUntilTheLastEnds() {
        Boolean afterInner;
        Boolean afterOuter;
        Boolean afterExtraOff;
        System.runAs(runner()) {
            PW_ProviderSlotsGuard.turnOn();
            PW_ProviderSlotsGuard.turnOn();
            PW_ProviderSlotsGuard.turnOff();
            afterInner = PW_ProviderSlotsGuard.isOn();
            PW_ProviderSlotsGuard.turnOff();
            afterOuter = PW_ProviderSlotsGuard.isOn();
            PW_ProviderSlotsGuard.turnOff();
            PW_ProviderSlotsGuard.turnOn();
            afterExtraOff = PW_ProviderSlotsGuard.isOn();
            PW_ProviderSlotsGuard.turnOff();
        }
        Assert.isTrue(afterInner, 'Still on while the outer save runs');
        Assert.isFalse(afterOuter, 'Off when the outer save ends');
        Assert.isTrue(afterExtraOff, 'An extra off never leaves the guard owing an on');
    }

    @IsTest
    static void theGuardChecks200ChecksInOneUpdateWithNoQuery() {
        List<PW_Background_Check__c> given = requested(200, runner());
        List<PW_Background_Check__c> changes = new List<PW_Background_Check__c>();
        for (PW_Background_Check__c check : given) {
            changes.add(new PW_Background_Check__c(Id = check.Id, PW_Status__c = 'Clear'));
        }
        Integer queries;
        List<String> errors;
        System.runAs(runner()) {
            Test.startTest();
            Integer before = Limits.getQueries();
            errors = errorsOf(Database.update(changes, false, AccessLevel.SYSTEM_MODE));
            queries = Limits.getQueries() - before;
            Test.stopTest();
        }
        Assert.areEqual(0, queries, 'The guard reads nothing');
        Assert.areEqual(200, errors.size(), 'One result per check');
        Assert.areEqual(new Set<String>{ portwoodOnly() }, new Set<String>(errors), 'Every change refused');
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM PW_Background_Check__c WHERE PW_Status__c = 'Clear' WITH SYSTEM_MODE],
            'No check changed'
        );
    }

    @IsTest
    static void noTriggerSettingSwitchesTheGuardOff() {
        PW_Background_Check__c check = requested(1, runner())[0];
        PW_TestDataFactory.createTriggerSetting(
            new Map<SObjectField, Object>{ PW_Trigger_Setting__c.PW_Skip_All__c => true }
        );
        PW_TriggerHandler.bypass('PW_BackgroundCheckGuard');
        List<String> errors;
        System.runAs(runner()) {
            Test.startTest();
            errors = errorsOf(
                Database.update(
                    new List<PW_Background_Check__c>{
                        new PW_Background_Check__c(Id = check.Id, PW_Status__c = 'Clear')
                    },
                    false,
                    AccessLevel.SYSTEM_MODE
                )
            );
            Test.stopTest();
        }
        Assert.areEqual(portwoodOnly(), errors[0], 'Skip All and a bypass do not switch the guard off');
    }
}

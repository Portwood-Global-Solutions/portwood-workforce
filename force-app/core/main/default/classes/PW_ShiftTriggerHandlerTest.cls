/**
 * Tests for PW_ShiftTriggerHandler and PW_ShiftTrigger: every new shift gets a check-in code, however
 * it is made, and a code someone set is kept.
 */
@IsTest(testFor='ApexClass:PW_ShiftTriggerHandler, ApexTrigger:PW_ShiftTrigger')
private class PW_ShiftTriggerHandlerTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void twoHundredShiftsGetTwoHundredDifferentCodesWithOneQuery() {
        System.runAs(runner()) {
            PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
            PW_TestDataFactoryScheduling.ShiftBuilder shifts = PW_TestDataFactoryScheduling.shift()
                .withRole(role.Id)
                .put('PW_Check_In_Ref__c', null);

            Test.startTest();
            Integer before = Limits.getQueries();
            List<PW_Shift__c> inserted = shifts.insertMany(200);
            Integer queries = Limits.getQueries() - before;
            Test.stopTest();

            Pattern code = Pattern.compile('[' + PW_ShiftDomain.ALPHABET + ']{' + PW_ShiftDomain.CODE_LENGTH + '}');
            Set<String> codes = new Set<String>();
            for (PW_Shift__c shift : [
                SELECT PW_Check_In_Ref__c
                FROM PW_Shift__c
                WHERE Id IN :inserted
                WITH SYSTEM_MODE
            ]) {
                Assert.isTrue(code.matcher(shift.PW_Check_In_Ref__c).matches(), 'Twelve characters from the alphabet');
                codes.add(shift.PW_Check_In_Ref__c);
            }
            Assert.areEqual(200, codes.size(), 'All different');
            Assert.areEqual(0, queries, 'The trigger reads nothing');
        }
    }

    @IsTest
    static void aCodeSomeoneSetIsKept() {
        System.runAs(runner()) {
            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().put('PW_Check_In_Ref__c', 'SORT-7Q2X').insertOne();

            PW_Shift__c saved = [SELECT PW_Check_In_Ref__c FROM PW_Shift__c WHERE Id = :shift.Id WITH SYSTEM_MODE];
            Assert.areEqual('SORT-7Q2X', saved.PW_Check_In_Ref__c, 'The code is kept');
        }
    }

    @IsTest
    static void theTriggerCanBeBypassed() {
        System.runAs(runner()) {
            PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
            PW_TriggerHandler.bypass('PW_Shift__c');
            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
                .withRole(role.Id)
                .put('PW_Check_In_Ref__c', null)
                .insertOne();
            PW_TriggerHandler.clearBypass('PW_Shift__c');

            PW_Shift__c saved = [SELECT PW_Check_In_Ref__c FROM PW_Shift__c WHERE Id = :shift.Id WITH SYSTEM_MODE];
            Assert.isNull(saved.PW_Check_In_Ref__c, 'A bypassed trigger sets no code');
        }
    }
}

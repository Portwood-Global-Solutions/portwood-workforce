/**
 * Tests for PW_ShiftDomain: check-in codes use only the alphabet with no look-alikes, a code that is
 * already taken is drawn again, and a code set in the same save is never handed out twice.
 */
@IsTest(testFor='ApexClass:PW_ShiftDomain')
private class PW_ShiftDomainTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void codesHaveNoLookAlikeCharacters() {
        System.runAs(runner()) {
            Set<String> seen = new Set<String>();
            for (Integer i = 0; i < 500; i++) {
                String code = PW_ShiftDomain.drawCode();
                Assert.areEqual(PW_ShiftDomain.CODE_LENGTH, code.length(), 'Eight characters');
                Assert.isFalse(code.containsAny('0O1IL'), 'No 0, O, 1, I, or L: ' + code);
                Assert.isTrue(code.containsOnly(PW_ShiftDomain.ALPHABET), 'Only the alphabet: ' + code);
                seen.add(code);
            }
            Assert.isTrue(seen.size() > 490, 'Codes are random');
        }
    }

    @IsTest
    static void aCodeThatIsTakenIsDrawnAgain() {
        System.runAs(runner()) {
            PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
            PW_TestDataFactoryScheduling.shift().withRole(role.Id).put('PW_Check_In_Ref__c', 'ABCDEFGH').insertOne();
            PW_ShiftDomain.nextDraws = new List<String>{ 'ABCDEFGH', 'ABCDEFGH', '23456789' };

            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
                .withRole(role.Id)
                .put('PW_Check_In_Ref__c', null)
                .insertOne();

            PW_Shift__c saved = [SELECT PW_Check_In_Ref__c FROM PW_Shift__c WHERE Id = :shift.Id WITH SYSTEM_MODE];
            Assert.areEqual('23456789', saved.PW_Check_In_Ref__c, 'The taken code is drawn again');
        }
    }

    @IsTest
    static void aCodeSetInTheSameSaveIsNotHandedOutAgain() {
        System.runAs(runner()) {
            List<PW_Shift__c> shifts = new List<PW_Shift__c>{
                new PW_Shift__c(PW_Check_In_Ref__c = 'CCCCCCCC'),
                new PW_Shift__c()
            };
            PW_ShiftDomain.nextDraws = new List<String>{ 'CCCCCCCC', 'DDDDDDDD', 'EEEEEEEE' };

            Test.startTest();
            PW_ShiftDomain.assignCheckInCodes(shifts);
            Test.stopTest();

            Assert.areEqual('CCCCCCCC', shifts[0].PW_Check_In_Ref__c, 'The set code is kept');
            Assert.areNotEqual('CCCCCCCC', shifts[1].PW_Check_In_Ref__c, 'Not handed out again');
            Assert.isNotNull(shifts[1].PW_Check_In_Ref__c, 'The other shift gets a code');
        }
    }

    @IsTest
    static void refusesTheSaveWhenEveryDrawnCodeIsTaken() {
        System.runAs(runner()) {
            PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
            PW_TestDataFactoryScheduling.shift().withRole(role.Id).put('PW_Check_In_Ref__c', 'AAAAAAAA').insertOne();
            PW_TestDataFactoryScheduling.shift().withRole(role.Id).put('PW_Check_In_Ref__c', 'BBBBBBBB').insertOne();
            List<PW_Shift__c> shifts = new List<PW_Shift__c>{ new PW_Shift__c() };
            PW_ShiftDomain.nextDraws = new List<String>{ 'AAAAAAAA', 'BBBBBBBB' };

            try {
                PW_ShiftDomain.assignCheckInCodes(shifts);
                Assert.fail('The save is refused');
            } catch (PW_Exception error) {
                Assert.isNull(shifts[0].PW_Check_In_Ref__c, 'No taken code is handed out');
            }
        }
    }
}

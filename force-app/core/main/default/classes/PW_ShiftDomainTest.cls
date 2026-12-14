/**
 * Tests for PW_ShiftDomain: check-in codes use only the alphabet with no look-alikes, a code set in
 * the same save is never handed out twice, and the database refuses a code another shift has.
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
                Assert.areEqual(PW_ShiftDomain.CODE_LENGTH, code.length(), 'Twelve characters');
                Assert.isFalse(code.containsAny('0O1IL'), 'No 0, O, 1, I, or L: ' + code);
                Assert.isTrue(code.containsOnly(PW_ShiftDomain.ALPHABET), 'Only the alphabet: ' + code);
                seen.add(code);
            }
            Assert.isTrue(seen.size() > 490, 'Codes are random');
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
    static void theDatabaseRefusesACodeAnotherShiftHas() {
        System.runAs(runner()) {
            PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
            PW_TestDataFactoryScheduling.shift()
                .withRole(role.Id)
                .put('PW_Check_In_Ref__c', 'AAAAAAAAAAAA')
                .insertOne();
            PW_ShiftDomain.nextDraws = new List<String>{ 'AAAAAAAAAAAA' };
            StatusCode refusal;

            try {
                PW_TestDataFactoryScheduling.shift().withRole(role.Id).put('PW_Check_In_Ref__c', null).insertOne();
            } catch (DmlException error) {
                refusal = error.getDmlType(0);
            }

            Assert.areEqual(StatusCode.DUPLICATE_VALUE, refusal, 'The unique field refuses the clash');
        }
    }
}

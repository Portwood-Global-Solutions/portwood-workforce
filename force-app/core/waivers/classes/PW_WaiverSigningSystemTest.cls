/**
 * Tests for PW_WaiverSigningSystem and PW_WaiverSigningViews (WVR-002): the pure helpers and the nightly path with nothing due.
 */
@IsTest(testFor='ApexClass:PW_WaiverSigningSystem, ApexClass:PW_WaiverSigningViews')
private class PW_WaiverSigningSystemTest {
    @IsTest
    static void viewsSkipPdfIdsThatAreNotFiles() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Contact ana = PW_TestDataFactory.contact().insertOne();
            PW_Waiver_Acceptance__c signature = new PW_Waiver_Acceptance__c(
                PW_Contact__c = ana.Id,
                PW_Status__c = 'Valid',
                PW_Pdf_File_Id__c = 'not-a-file',
                PW_Typed_Name__c = 'Ana Ruiz'
            );
            List<PW_Waiver_Acceptance__c> signatures = new List<PW_Waiver_Acceptance__c>{ signature };

            Assert.areEqual(0, PW_WaiverSigningViews.pdfIdsOf(signatures).size(), 'Not a ContentVersion Id');
            PW_SignedWaiverViewDto view = PW_WaiverSigningViews.views(signatures, new Map<Id, ContentVersion>())[0];
            Assert.isNull(view.signedPdf, 'No link');
            Assert.areEqual('Ana Ruiz', view.signedByName, 'The typed name when no name is loaded');
            Assert.isFalse(view.expiresSoon, 'No end date');
        }
    }

    @IsTest
    static void statusesAndAgesFollowTheSettings() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PW_Waiver_Acceptance__c lapsed = new PW_Waiver_Acceptance__c(
                PW_Status__c = 'Valid',
                PW_Expires_On__c = Date.today().addDays(-1)
            );
            Assert.areEqual('Expired', PW_WaiverSigningViews.statusOf(lapsed), 'Past its last day');
            Assert.isFalse(PW_WaiverSigningViews.isCurrent(lapsed), 'It no longer counts');
            Assert.isTrue(PW_WaiverSigningViews.reminderDays() >= 1, 'At least a day ahead');
            Assert.isFalse(PW_WaiverSigningViews.isMinor(new Contact()), 'No birthdate is an adult');
            Assert.isTrue(
                PW_WaiverSigningViews.isMinor(new Contact(Birthdate = Date.today().addYears(-15))),
                'Fifteen'
            );
            Assert.isFalse(
                PW_WaiverSigningViews.isMinor(new Contact(Birthdate = Date.today().addYears(-30))),
                'Thirty'
            );
        }
    }

    @IsTest
    static void theTextHashIsTheStoredOneOrTheHashOfTheText() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Assert.areEqual(
                'abc',
                PW_WaiverSigningViews.digestOf(new PW_Waiver_Template__c(PW_Body_Digest__c = 'ABC')),
                'The stored hash, lowercase'
            );
            Assert.areEqual(
                PW_Digest.sha256Hex('<p>x</p>'),
                PW_WaiverSigningViews.digestOf(new PW_Waiver_Template__c(PW_Body__c = '<p>x</p>')),
                'The hash of the text when none is stored'
            );
        }
    }

    @IsTest
    static void expiryWithNothingDueChangesNothing() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Assert.areEqual(
                0,
                PW_WaiverSigningSystem.expire(new List<PW_Waiver_Acceptance__c>(), Date.today()),
                'Nothing expired'
            );
            Assert.areEqual(0, PW_WaiverSigningSystem.due(Date.today(), 200).size(), 'Nothing due');
        }
    }
}

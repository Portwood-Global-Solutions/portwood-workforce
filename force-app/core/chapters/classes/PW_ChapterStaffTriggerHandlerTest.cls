@IsTest(testFor='ApexClass:PW_ChapterStaffTriggerHandler, ApexTrigger:PW_ChapterStaffTrigger')
private class PW_ChapterStaffTriggerHandlerTest {
    private static User userWith(String accessName) {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ accessName });
    }

    private static String refusal(Id chapterId, Id userId) {
        try {
            PW_TestDataFactoryPrograms.chapterStaff().withChapter(chapterId).withUser(userId).insertOne();
        } catch (DmlException error) {
            return error.getDmlMessage(0);
        }
        return null;
    }

    @IsTest
    static void aBlankUserOrASecondRecordForTheSamePersonIsRefused() {
        User sam = userWith('PW_Shift_Lead');
        User lee = userWith('PW_Event_Staff');
        System.runAs(userWith('PW_Admin')) {
            PW_Chapter__c north = PW_TestDataFactoryPrograms.chapter().insertOne();
            PW_Chapter_Staff__c saved = PW_TestDataFactoryPrograms.chapterStaff()
                .withChapter(north.Id)
                .withUser(sam.Id)
                .insertOne();
            Assert.areEqual(System.Label.PW_Error_Chp_Staff_No_User, refusal(north.Id, null), 'A user is needed');
            Assert.areEqual(
                System.Label.PW_Error_Chp_Staff_Duplicate,
                refusal(north.Id, sam.Id),
                'Sam is already on North\'s staff'
            );
            Assert.isNull(refusal(north.Id, lee.Id), 'Lee can join');
            Database.SaveResult moved = Database.update(
                new PW_Chapter_Staff__c(Id = saved.Id, PW_User__c = lee.Id),
                false
            );
            Assert.areEqual(
                System.Label.PW_Error_Chp_Staff_Duplicate,
                moved.getErrors()[0].getMessage(),
                'Sam\'s record cannot become a second record for Lee'
            );
            Assert.areEqual(
                System.Label.PW_Error_Chp_Staff_No_User,
                Database.update(new PW_Chapter_Staff__c(Id = saved.Id, PW_User__c = null), false).getErrors()[0]
                    .getMessage(),
                'The user cannot be cleared'
            );
            Assert.isTrue(
                Database.update(new PW_Chapter_Staff__c(Id = saved.Id, PW_User__c = sam.Id), false).isSuccess(),
                'Saving Sam\'s own record again is fine'
            );
        }
    }

    @IsTest
    static void duplicatesInOneSaveAreRefusedRowByRow() {
        User sam = userWith('PW_Shift_Lead');
        System.runAs(userWith('PW_Admin')) {
            PW_Chapter__c north = PW_TestDataFactoryPrograms.chapter().insertOne();
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Integer index = 0; index < 2; index++) {
                rows.add(
                    new Map<SObjectField, Object>{
                        PW_Chapter_Staff__c.PW_Chapter__c => north.Id,
                        PW_Chapter_Staff__c.PW_User__c => sam.Id
                    }
                );
            }
            try {
                PW_TestDataFactoryPrograms.chapterStaff().insertRows(rows);
                Assert.fail('Two records for Sam in one save must be refused');
            } catch (DmlException error) {
                Assert.areEqual(1, error.getNumDml(), 'Only the second record is refused');
                Assert.areEqual(System.Label.PW_Error_Chp_Staff_Duplicate, error.getDmlMessage(0), 'It is a duplicate');
            }
        }
    }

    @IsTest
    static void eachStaffSaveQueuesItsOwnSync() {
        List<User> staff = new List<User>{ userWith('PW_Shift_Lead'), userWith('PW_Event_Staff') };
        System.runAs(userWith('PW_Admin')) {
            List<PW_Chapter__c> chapters = PW_TestDataFactoryPrograms.chapter().insertMany(100);
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (PW_Chapter__c chapter : chapters) {
                for (User member : staff) {
                    rows.add(
                        new Map<SObjectField, Object>{
                            PW_Chapter_Staff__c.PW_Chapter__c => chapter.Id,
                            PW_Chapter_Staff__c.PW_User__c => member.Id
                        }
                    );
                }
            }
            Test.startTest();
            List<PW_Chapter_Staff__c> saved = PW_TestDataFactoryPrograms.chapterStaff().insertRows(rows);
            Assert.areEqual(1, Limits.getQueueableJobs(), 'Two hundred new staff queue one sync');
            delete saved[0];
            undelete saved[0];
            update new PW_Chapter_Staff__c(Id = saved[1].Id, PW_User__c = saved[1].PW_User__c);
            Assert.areEqual(4, Limits.getQueueableJobs(), 'The delete, undelete, and update each queue their own sync');
            Test.stopTest();
            Assert.areEqual(200, [SELECT COUNT() FROM PW_Chapter_Staff__c], 'Every staff record is saved');
        }
    }

    @IsTest
    static void withNoQueueableLeftTheSaveStillWorks() {
        User sam = userWith('PW_Shift_Lead');
        System.runAs(userWith('PW_Admin')) {
            PW_Chapter__c north = PW_TestDataFactoryPrograms.chapter().insertOne();
            Integer calls = 0;
            while (Limits.getQueueableJobs() < Limits.getLimitQueueableJobs() && calls < 100) {
                PW_ChapterStaffSyncJob.queue(new Set<Id>{ north.Id });
                calls++;
            }
            Assert.areEqual(0, PW_ChapterStaffSyncJob.queue(new Set<Id>{ north.Id }), 'No Queueable is left');
            PW_TestDataFactoryPrograms.chapterStaff().withChapter(north.Id).withUser(sam.Id).insertOne();
            Assert.areEqual(1, [SELECT COUNT() FROM PW_Chapter_Staff__c], 'The save goes on without a sync');
        }
    }
}

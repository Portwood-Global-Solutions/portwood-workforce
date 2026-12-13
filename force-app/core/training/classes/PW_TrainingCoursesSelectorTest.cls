/**
 * Tests for PW_TrainingCoursesSelector (TRN-001, TRN-007): the staff queries run in user mode, so a user
 * without Portwood access reads nothing.
 */
@IsTest(testFor='ApexClass:PW_TrainingCoursesSelector')
private class PW_TrainingCoursesSelectorTest {
    @IsTest
    static void selectsCoursesQuestionsAndEnrollmentsForACoordinator() {
        System.runAs(PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne()) {
            PW_Course__c course = PW_TestDataFactoryTraining.course().put('Name', 'Safe Lifting').insertOne();
            PW_TestDataFactoryTraining.quizQuestion().withCourse(course.Id).insertMany(2);
            Contact ana = PW_TestDataFactory.createContacts(1)[0];
            PW_Course_Enrollment__c enrolled = PW_TestDataFactoryTraining.courseEnrollment()
                .withCourse(course.Id)
                .withContact(ana.Id)
                .withStatus('Passed')
                .insertOne();
            PW_TrainingCoursesSelector selector = new PW_TrainingCoursesSelector();

            Test.startTest();
            List<PW_Course__c> byId = selector.selectCoursesWithQuestions(new Set<Id>{ course.Id });
            List<PW_Course__c> all = selector.selectAllCoursesWithQuestions();
            Map<String, Integer> counts = selector.countEnrollments(new Set<Id>{ course.Id }).get(course.Id);
            List<PW_Course__c> withEnrollments = selector.selectCourseWithEnrollments(course.Id, new Set<Id>{ ana.Id });
            List<PW_Course_Enrollment__c> enrollments = selector.selectEnrollmentsWithCourse(
                new Set<Id>{ enrolled.Id }
            );
            List<PW_Course__c> one = selector.selectCourse(course.Id);
            List<PW_Course_Enrollment__c> roster = selector.selectRoster(course.Id);
            Test.stopTest();

            Assert.areEqual(course.Id, one[0].Id, 'The course should be read by Id');
            Assert.areEqual(ana.Id, roster[0].PW_Contact__c, 'Ana should be on the roster');
            Assert.areEqual(2, byId[0].PW_Quiz_Questions__r.size(), 'The course should carry its 2 questions');
            Assert.areEqual(1, all.size(), 'The one course should be listed');
            Assert.areEqual(1, counts.get(PW_TrainingCoursesSelector.ALL), 'One enrollment in all');
            Assert.areEqual(1, counts.get('Passed'), 'One enrollment is Passed');
            Assert.areEqual(
                enrolled.Id,
                withEnrollments[0].PW_Enrollments__r[0].Id,
                'Ana\'s enrollment should be found'
            );
            Assert.areEqual('Safe Lifting', enrollments[0].PW_Course__r.Name, 'The enrollment should carry its course');
            Assert.isTrue(enrollments[0].UserRecordAccess.HasEditAccess, 'The coordinator owns the enrollment');
        }
    }

    @IsTest
    static void aUserWithoutPortwoodAccessReadsNothing() {
        PW_Course__c course = PW_TestDataFactoryTraining.course().insertOne();
        System.runAs(PW_TestDataFactory.user().insertOne()) {
            try {
                new PW_TrainingCoursesSelector().selectAllCoursesWithQuestions();
                Assert.fail('A user without access should not read courses');
            } catch (QueryException error) {
                Assert.isNotNull(error.getMessage(), 'User mode should refuse the query');
            }
            try {
                new PW_TrainingCoursesSelector().selectCourseWithEnrollments(course.Id, new Set<Id>());
                Assert.fail('A user without access should not read a course');
            } catch (QueryException error) {
                Assert.isNotNull(error.getMessage(), 'User mode should refuse the query');
            }
        }
    }
}

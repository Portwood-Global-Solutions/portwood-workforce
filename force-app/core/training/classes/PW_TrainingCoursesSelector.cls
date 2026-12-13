/**
 * Every staff query for the Courses part of the Training service: courses, their quiz questions,
 * and enrollments. Queries run in user mode, so staff read only what their access allows.
 */
public inherited sharing class PW_TrainingCoursesSelector {
    /** The most courses the Training screen lists at once. */
    @TestVisible
    private static final Integer MAX_COURSES = 2000;
    /** The key countEnrollments uses for all enrollments of a course. */
    public static final String ALL = '*';
    private static final String PASSED = 'Passed';

    /**
     * Reads courses by Id, with the Ids of their quiz questions.
     * @param courseIds the courses to read
     * @return the courses the running user can see
     */
    public List<PW_Course__c> selectCoursesWithQuestions(Set<Id> courseIds) {
        return [
            SELECT
                Id,
                Name,
                PW_Delivery__c,
                PW_Content_Link__c,
                PW_Minimum_Score__c,
                PW_Valid_For_Months__c,
                PW_Active__c,
                (SELECT Id FROM PW_Quiz_Questions__r)
            FROM PW_Course__c
            WHERE Id IN :courseIds
            WITH USER_MODE
        ];
    }

    /**
     * Reads every course by name, with the Ids of their quiz questions.
     * @return the courses the running user can see
     */
    public List<PW_Course__c> selectAllCoursesWithQuestions() {
        return [
            SELECT
                Id,
                Name,
                PW_Delivery__c,
                PW_Content_Link__c,
                PW_Minimum_Score__c,
                PW_Valid_For_Months__c,
                PW_Active__c,
                (SELECT Id FROM PW_Quiz_Questions__r)
            FROM PW_Course__c
            WITH USER_MODE
            ORDER BY Name, Id
            LIMIT :MAX_COURSES
        ];
    }

    /**
     * Counts enrollments per course: all of them under the key '*', and each status under its name.
     * @param courseIds the courses to count
     * @return the counts for every course asked for, with '*' and 'Passed' always present
     */
    public Map<Id, Map<String, Integer>> countEnrollments(Set<Id> courseIds) {
        Map<Id, Map<String, Integer>> byCourse = new Map<Id, Map<String, Integer>>();
        for (Id courseId : courseIds) {
            byCourse.put(courseId, new Map<String, Integer>{ ALL => 0, PASSED => 0 });
        }
        for (AggregateResult row : [
            SELECT PW_Course__c, PW_Status__c, COUNT(Id) total
            FROM PW_Course_Enrollment__c
            WHERE PW_Course__c IN :courseIds
            WITH USER_MODE
            GROUP BY PW_Course__c, PW_Status__c
        ]) {
            Map<String, Integer> counts = byCourse.get((Id) row.get('PW_Course__c'));
            Integer total = (Integer) row.get('total');
            counts.put((String) row.get('PW_Status__c'), total);
            counts.put(ALL, counts.get(ALL) + total);
        }
        return byCourse;
    }

    /**
     * Reads one course with the enrollments some people already have in it.
     * @param courseId the course
     * @param contactIds the people
     * @return the course, or an empty list when the running user cannot see it
     */
    public List<PW_Course__c> selectCourseWithEnrollments(Id courseId, Set<Id> contactIds) {
        return [
            SELECT Id, Name, (SELECT Id, PW_Contact__c FROM PW_Enrollments__r WHERE PW_Contact__c IN :contactIds)
            FROM PW_Course__c
            WHERE Id = :courseId
            WITH USER_MODE
        ];
    }

    /**
     * Reads enrollments with their course and whether the running user may edit them.
     * @param enrollmentIds the enrollments
     * @return the enrollments the running user can see
     */
    public List<PW_Course_Enrollment__c> selectEnrollmentsWithCourse(Set<Id> enrollmentIds) {
        return [
            SELECT
                Id,
                PW_Contact__c,
                PW_Course__c,
                PW_Status__c,
                PW_Attempts__c,
                PW_Qualification__c,
                PW_Course__r.Name,
                PW_Course__r.PW_Valid_For_Months__c,
                UserRecordAccess.HasEditAccess
            FROM PW_Course_Enrollment__c
            WHERE Id IN :enrollmentIds
            WITH USER_MODE
        ];
    }

    /**
     * Reads one course by Id, to tell a missing course from an empty roster.
     * @param courseId the course
     * @return the course, or an empty list when it is gone or the running user cannot see it
     */
    public List<PW_Course__c> selectCourse(Id courseId) {
        return [SELECT Id FROM PW_Course__c WHERE Id = :courseId WITH USER_MODE LIMIT 1];
    }

    /**
     * Reads everyone enrolled in one course, by name, for the course roster.
     * @param courseId the course
     * @return at most 2,000 enrollments the running user can see, sorted by the person's name
     */
    public List<PW_Course_Enrollment__c> selectRoster(Id courseId) {
        return [
            SELECT Id, PW_Contact__c, PW_Contact__r.Name, PW_Status__c, PW_Score__c, PW_Attempts__c, PW_Completed_On__c
            FROM PW_Course_Enrollment__c
            WHERE PW_Course__c = :courseId
            WITH USER_MODE
            ORDER BY PW_Contact__r.Name, Id
            LIMIT :MAX_COURSES
        ];
    }
}

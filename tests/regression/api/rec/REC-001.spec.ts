// Regression script for REC-001 (API, through the Apex REST resources): Recognition service: awards.
// Skeleton written by tools/generators/regression from the @card:REC-001 scenarios in
// score/acceptance/rec.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('REC-001 Recognition service: awards', () => {
    test.fixme(
        'Give any milestones and badges volunteers have newly earned (after hours approval, and nightly for anniversaries) @card:REC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:REC-001 @api @op:Recognition.evaluateAwards @system
            // Given these milestones exist:
            //   | Milestone Name | Type  | Reached At | Badge        | Active |
            //   | 50 Hours       | Hours | 50         | Half Century | true   |
            //   | 100 Hours      | Hours | 100        | Century      | true   |
            //   | One Year       | Years | 1          | One Year     | true   |
            // And the milestones and badges are these records
            //   """
            //   Milestone = PW_Milestone__c (Name, PW_Milestone_Type__c, PW_Threshold__c, PW_Badge__c -> PW_Badge__c by Name, PW_Active__c)
            //   Badge = PW_Badge__c (Name, PW_Active__c = true)
            //   """
            // And a volunteer "Ana Ruiz" with Volunteer Since one year ago today
            // And Ana already has the "50 Hours" milestone, reached 2 months ago
            // And Hours.getHoursTotals answers 104 approved hours and 12 completed shifts for Ana
            // When the system evaluates awards for Ana
            // Then Ana has a Volunteer Milestone for "100 Hours" with Reached On today and Thanked true
            // And Ana has a Volunteer Milestone for "One Year" with Reached On today
            // And Ana has a Volunteer Badge "Century" and a Volunteer Badge "One Year", each with Earned On today
            //   """
            //   Volunteer Milestone = PW_Volunteer_Milestone__c (PW_Contact__c, PW_Milestone__c, PW_Reached_On__c, PW_Notified__c)
            //   Volunteer Badge = PW_Volunteer_Badge__c (PW_Contact__c, PW_Badge__c, PW_Earned_On__c)
            //   """
            // And Ana still has exactly one Volunteer Milestone for "50 Hours"
            // And the answer has one AwardResult for Ana listing the "100 Hours" and "One Year" milestones and the "Century" and "One Year" badges
            // And a "Milestone reached" email (PW_Milestone_Reached) is queued for Ana for each new milestone
        }
    );

    test.fixme('An award pass never gives the same milestone twice @card:REC-001', { tag: '@api' }, async () => {
        // Tags: @card:REC-001 @api @op:Recognition.evaluateAwards @system
        // Given a milestone "100 Hours" of Type "Hours" Reached At 100 with Badge "Century"
        // And a volunteer "Ana Ruiz" who already has the "100 Hours" milestone and the "Century" badge
        // And Hours.getHoursTotals answers 130 approved hours for Ana
        // When the system evaluates awards for Ana again
        // Then Ana still has exactly one Volunteer Milestone for "100 Hours" and one Volunteer Badge "Century"
        // And the answer has an AwardResult for Ana with no milestones and no badges
        // And no email is queued for Ana
    });

    test.fixme('Evaluate awards is refused for more than 200 people @card:REC-001', { tag: '@api' }, async () => {
        // Tags: @card:REC-001 @api @op:Recognition.evaluateAwards @system @negative
        // Given 201 volunteers
        // When the system evaluates awards for all 201 volunteers in one call
        // Then the call is refused with "PW_Error_Too_Many"
        // And no Volunteer Milestone or Volunteer Badge is created
    });

    test.fixme('Evaluate awards for 200 volunteers in one call @card:REC-001', { tag: '@api' }, async () => {
        // Tags: @card:REC-001 @api @op:Recognition.evaluateAwards @system @bulk
        // Given a milestone "100 Hours" of Type "Hours" Reached At 100 with Badge "Century"
        // And 200 volunteers, each with 120 approved hours from Hours.getHoursTotals and no milestones yet
        // When the system evaluates awards for all 200 volunteers in one call
        // Then each of the 200 volunteers has one Volunteer Milestone for "100 Hours" and one Volunteer Badge "Century"
        // And 200 "Milestone reached" email (PW_Milestone_Reached)s are queued
        // And the call stays within 6 SOQL queries, 3 DML statements, and 3000 ms of CPU
    });

    test.fixme(
        'The nightly recognition job gives anniversary badges to 200 volunteers @card:REC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:REC-001 @api @op:Recognition.evaluateAwards @system @bulk
            // Given a milestone "Five Years" of Type "Years" Reached At 5 with Badge "Five Years"
            // And 200 volunteers whose Volunteer Since is exactly five years ago today
            //   """
            //   Contact.PW_Volunteer_Since__c = today - 5 years
            //   Job = PW_RecognitionJob (nightly 03:00, batch size 200), registered in the job catalog
            //   """
            // When PW_RecognitionJob runs one batch of 200 volunteers
            // Then each of the 200 volunteers has a Volunteer Badge "Five Years" with Earned On today
            // And the batch stays within the budget of Recognition.evaluateAwards: 6 SOQL queries, 3 DML statements, and 3000 ms of CPU
        }
    );

    test.fixme('Save a milestone @card:REC-001', { tag: '@api' }, async () => {
        // Tags: @card:REC-001 @api @op:Recognition.saveMilestone
        // Given a coordinator
        // And a badge "Century" exists
        // When the coordinator saves a milestone:
        //   """
        //   { "draft": { "name": "100 Hours", "thresholdHours": 100, "emailCertificate": true } }
        //   """
        // Then a Milestone "100 Hours" exists with Type "Hours", Reached At 100, Email Certificate true, and Active true
        //   """
        //   Milestone = PW_Milestone__c (PW_Milestone_Type__c = Hours, PW_Threshold__c = 100, PW_Email_Award__c = true, PW_Active__c = true)
        //   """
        // And the answer is a MilestoneView with name "100 Hours", thresholdHours 100, and a milestoneId for the new record
    });

    test.fixme('Save a milestone counted in shifts @card:REC-001', { tag: '@api' }, async () => {
        // Tags: @card:REC-001 @api @op:Recognition.saveMilestone
        // Given a coordinator
        // When the coordinator saves a milestone:
        //   """
        //   { "draft": { "name": "25 Shifts", "thresholdShifts": 25, "emailCertificate": false } }
        //   """
        // Then a Milestone "25 Shifts" exists with Type "Shifts", Reached At 25, and Email Certificate false
    });

    test.fixme(
        'Save milestone is refused: Set a number of hours, shifts, or years @card:REC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:REC-001 @api @op:Recognition.saveMilestone @negative
            // Given a coordinator
            // When the coordinator saves a milestone:
            //   """
            //   { "draft": { "name": "Big Helper", "emailCertificate": false } }
            //   """
            // Then the call is refused with "PW_Error_Rec_No_Threshold"
            // And no Milestone is saved
        }
    );

    test.fixme('Save milestone is refused when the name is blank @card:REC-001', { tag: '@api' }, async () => {
        // Tags: @card:REC-001 @api @op:Recognition.saveMilestone @negative
        // Given a coordinator
        // When the coordinator saves a milestone:
        //   """
        //   { "draft": { "name": "", "thresholdHours": 10, "emailCertificate": false } }
        //   """
        // Then the call is refused with "PW_Error_Validation"
        // And no Milestone is saved
    });

    test.fixme(
        'Save milestone changes nothing for a user without a Portwood permission set @card:REC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:REC-001 @api @op:Recognition.saveMilestone @negative @security
            // Given a user with no Portwood permission set
            //   """
            //   None of PW_Admin, PW_Coordinator, PW_Chapter_Coordinator
            //   """
            // When that user saves a milestone named "100 Hours" at 100 hours
            // Then the call is refused
            // And no Milestone is saved
        }
    );

    test.fixme("The org's milestones @card:REC-001", { tag: '@api' }, async () => {
        // Tags: @card:REC-001 @api @op:Recognition.listMilestones
        // Given a coordinator
        // And these milestones exist:
        //   | Milestone Name | Type   | Reached At | Active |
        //   | 10 Hours       | Hours  | 10         | true   |
        //   | 100 Hours      | Hours  | 100        | true   |
        //   | 25 Shifts      | Shifts | 25         | true   |
        // When the coordinator lists the milestones
        // Then the answer has 3 MilestoneViews
        // And "10 Hours" and "100 Hours" carry thresholdHours 10 and 100, and "25 Shifts" carries thresholdShifts 25
        // And no MilestoneView has a reachedOn date, because the list is not about one volunteer
    });

    test.fixme('Staff give a badge by hand @card:REC-001', { tag: '@api' }, async () => {
        // Tags: @card:REC-001 @api @op:Recognition.awardBadge
        // Given a coordinator
        // And a badge "Food Rescue Hero"
        // And volunteers "Ana Ruiz" and "Ben Cole"
        // When the coordinator gives the "Food Rescue Hero" badge to Ana and Ben
        // Then Ana and Ben each have a Volunteer Badge "Food Rescue Hero" with Earned On today and Given By the coordinator
        //   """
        //   Volunteer Badge = PW_Volunteer_Badge__c (PW_Badge__c, PW_Contact__c, PW_Earned_On__c, PW_Given_By__c = the running User)
        //   """
        // And the answer has 2 RecordResults, both with success true and the new Volunteer Badge Id
    });

    test.fixme('Give badge is refused for a badge that no longer exists @card:REC-001', { tag: '@api' }, async () => {
        // Tags: @card:REC-001 @api @op:Recognition.awardBadge @negative
        // Given a coordinator
        // And a volunteer "Ana Ruiz"
        // And a badge "Old Badge" that was deleted
        // When the coordinator gives the "Old Badge" badge to Ana
        // Then the call is refused with "PW_Error_Not_Found"
        // And Ana has no Volunteer Badge
    });

    test.fixme(
        'One bad person does not stop a badge from reaching the others @card:REC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:REC-001 @api @op:Recognition.awardBadge @negative
            // Given a coordinator
            // And a badge "Food Rescue Hero"
            // And a volunteer "Ana Ruiz" and a person "Gone Person" who was deleted
            // When the coordinator gives the "Food Rescue Hero" badge to Ana and Gone Person
            // Then Ana has a Volunteer Badge "Food Rescue Hero"
            // And the answer has 2 RecordResults: Ana's with success true, and Gone Person's with success false and errorKey "PW_Error_Not_Found"
        }
    );

    test.fixme('Give a badge to 200 people in one call @card:REC-001', { tag: '@api' }, async () => {
        // Tags: @card:REC-001 @api @op:Recognition.awardBadge @bulk
        // Given a coordinator
        // And a badge "Food Rescue Hero"
        // And 200 volunteers
        // When the coordinator gives the "Food Rescue Hero" badge to all 200 volunteers
        // Then each of the 200 volunteers has a Volunteer Badge "Food Rescue Hero"
        // And the answer has 200 RecordResults with success true
        // And the call stays within 2 SOQL queries, 1 DML statement, and 500 ms of CPU
    });

    test.fixme(
        'Make milestone certificate PDFs through the document provider and email them @card:REC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:REC-001 @api @op:Recognition.issueCertificates
            // Given a coordinator
            // And a document provider is set up that turns a certificate into a one-page PDF
            //   """
            //   A test PW_DocumentProvider registered for the run (the DocGen bridge in a DocGen org)
            //   """
            // And a milestone "100 Hours" with Email Certificate true
            // And volunteers "Ana Ruiz" and "Ben Cole", who each reached "100 Hours" this week and have no certificate yet
            // When the coordinator issues certificates for Ana's and Ben's Volunteer Milestones
            // Then a PDF file is saved for each of them
            //   """
            //   ContentVersion, one per Volunteer Milestone; PW_Volunteer_Milestone__c.PW_Award_File_Id__c holds its Id
            //   """
            // And each Volunteer Milestone's Certificate File ID points to its PDF
            // And the answer has 2 FileLinks, each with a file name ending in ".pdf" and a download URL
            // And a "Milestone certificate" email (PW_Milestone_Award_Pdf) is queued for Ana and for Ben, each related to their Volunteer Milestone
        }
    );

    test.fixme(
        'Issue certificates is refused: Certificates need a document provider. Check Portwood Settings @card:REC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:REC-001 @api @op:Recognition.issueCertificates @negative
            // Given a coordinator
            // And no document provider is set up
            // And a volunteer "Ana Ruiz" who reached the "100 Hours" milestone this week
            // When the coordinator issues certificates for Ana's Volunteer Milestone
            // Then the call is refused with "PW_Error_Rec_No_Document_Provider"
            // And no file is saved
            // And no email is queued
        }
    );

    test.fixme(
        'Issue certificates is refused for more than 200 milestones @card:REC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:REC-001 @api @op:Recognition.issueCertificates @negative
            // Given a coordinator
            // And a document provider is set up
            // And 201 Volunteer Milestones
            // When the coordinator issues certificates for all 201 in one call
            // Then the call is refused with "PW_Error_Too_Many"
            // And no file is saved
        }
    );

    test.fixme('Make 200 certificates in one call @card:REC-001', { tag: '@api' }, async () => {
        // Tags: @card:REC-001 @api @op:Recognition.issueCertificates @bulk
        // Given a coordinator
        // And a document provider is set up
        // And 200 volunteers who each reached the "100 Hours" milestone this week with no certificate
        // When the coordinator issues certificates for all 200 Volunteer Milestones
        // Then 200 PDF files are saved and each Volunteer Milestone's Certificate File ID is set
        // And 200 "Milestone certificate" email (PW_Milestone_Award_Pdf)s are queued
        // And the call stays within 3 SOQL queries, 3 DML statements, 8000 ms of CPU, and 8000 KB of heap
    });
});

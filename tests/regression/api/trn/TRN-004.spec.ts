// Regression script for TRN-004 (API, through the Apex REST resources): Check uploaded credentials.
// Skeleton written by tools/generators/regression from the @card:TRN-004 scenarios in
// score/acceptance/trn.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('TRN-004 Check uploaded credentials', () => {
    test.fixme(
        'A coordinator approves a first aid card with an expiry date @card:TRN-004',
        { tag: '@api' },
        async () => {
            // Tags: @card:TRN-004 @api @ui @op:Training.listCredentialsToVerify @op:Training.decideCredentials
            // Given a coordinator has the Console open on Credentials to check
            //   """
            //   {{org}}/lightning/n/PW_Console#/training/credentials
            //   """
            // And "Ana Ruiz" uploaded a Pending "First Aid Card" with a proof file and no expiry date
            // When the coordinator clicks Ana's row, looks at the file, sets the expiry date to one year from today, and clicks Approve
            // Then Ana's "First Aid Card" leaves the list
            // And Ana's Credential has Status "Valid", Expires On one year from today, and Verified By the coordinator
            // And a "Credential approved" email (PW_Proof_Approved) is queued for Ana
        }
    );

    test.fixme('A rejected credential needs a reason @card:TRN-004', { tag: '@api' }, async () => {
        // Tags: @card:TRN-004 @api @ui @op:Training.decideCredentials @negative
        // Given a coordinator has the Console open on Credentials to check
        // And "Ben Cole" uploaded a Pending "Food Handler" card
        // When the coordinator clicks Ben's row and clicks Reject without typing a reason
        // Then the step shows the message for "PW_Error_Validation" beside the reason box
        // And Ben's Credential is still "Pending" and still in the list
        // And no email is queued for Ben
    });

    test.fixme('An approved credential counts for eligibility @card:TRN-004', { tag: '@api' }, async () => {
        // Tags: @card:TRN-004 @api @ui @op:Training.decideCredentials
        // Given a coordinator has the Console open on Credentials to check
        // And a role "Kitchen Helper" with a blocking Requirement of Type "Certification" and Credential Name "Food Handler"
        //   """
        //   PW_Requirement__c (PW_Requirement_Type__c = Certification, PW_Qualification_Name__c = Food Handler, PW_Blocking__c = true), linked by PW_Role_Requirement__c
        //   """
        // And a shift "Kitchen Helper" that starts in 3 days
        // And "Ben Cole" uploaded a Pending "Food Handler" card, so Eligibility.checkEligibility blocks him from the shift
        // When the coordinator approves Ben's "Food Handler" card with an expiry date next year
        // Then Ben's Credential has Status "Valid"
        // And Eligibility.checkEligibility for Ben and "Kitchen Helper" now answers eligible true
        // And Ben can sign up for "Kitchen Helper" in the portal
    });

    test.fixme(
        'Approving more than 200 credentials at once says to pick fewer @card:TRN-004',
        { tag: '@api' },
        async () => {
            // Tags: @card:TRN-004 @api @ui @op:Training.decideCredentials @negative
            // Given a coordinator has the Console open on Credentials to check
            // And 201 Pending Credentials
            // When the coordinator selects all 201 and clicks Approve
            // Then the step shows the message for "PW_Error_Too_Many"
            // And every Credential is still "Pending"
        }
    );
});

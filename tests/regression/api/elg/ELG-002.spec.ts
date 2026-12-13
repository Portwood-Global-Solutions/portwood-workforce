// Regression script for ELG-002 (API, through the Apex REST resources): Eligibility service: compliance.
// Skeleton written by tools/generators/regression from the @card:ELG-002 scenarios in
// score/acceptance/elg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('ELG-002 Eligibility service: compliance', () => {
    test.fixme(
        'Give the compliance badge and requirement list for each person (Volunteer 360, the volunteer summary card) @card:ELG-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:ELG-002 @api @op:Eligibility.getComplianceSummary
            // Given active blocking Requirements "General Waiver 2027" (Waiver) and "Food Handler" (Certification)
            // And a volunteer "Ana Ruiz" with a Valid waiver expiring in 200 days and a Valid "Food Handler" Credential expiring in 300 days
            // And a volunteer "Ben Cole" with a Valid waiver and a Valid "Food Handler" Credential expiring in 20 days
            // And a volunteer "Cal Diaz" with an Expired waiver and no "Food Handler" Credential
            // And a coordinator with the PW_Coordinator permission set group
            // When the coordinator asks for the compliance summary of Ana, Ben, and Cal
            // Then Ana's badge is "Green", both items are "Met", and nextExpiry is the waiver's Expires On
            // And Ben's badge is "Amber" and his "Food Handler" item is "Expiring" with expiresOn in 20 days
            // And Cal's badge is "Red", his waiver item is "Expired" and his "Food Handler" item is "Missing", both blocking
            // And each item has its requirementId, requirementType, and name
            // And the call stays within 6 SOQL queries and 0 DML statements
        }
    );

    test.fixme(
        'Give the signed-in person their own to-dos, such as "Sign the 2027 waiver" @card:ELG-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:ELG-002 @api @op:Eligibility.getMyComplianceSummary @guest
            // Given an active blocking Requirement for the Waiver Template "General Waiver 2027"
            // And a volunteer "Ana Ruiz" whose waiver for the 2026 version Expired yesterday, signed in to the portal
            // And a volunteer "Ben Cole" with a Missing background check
            // When Ana asks for her own compliance summary
            // Then the answer has Ana's contactId and badge "Red"
            // And one item for "General Waiver 2027" with state "Expired" and an actionKey to sign it
            // And nothing in the answer is about Ben
            // And the call stays within 6 SOQL queries and 0 DML statements
        }
    );

    test.fixme(
        'Compliance summary is refused with no people or more than 200 @card:ELG-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:ELG-002 @api @op:Eligibility.getComplianceSummary @negative
            // Given 201 volunteers
            // And a coordinator with the PW_Coordinator permission set group
            // When the coordinator asks for the summary of an empty list, and then of all 201
            // Then the first call is refused with "PW_Error_Validation"
            // And the second call is refused with "PW_Error_Too_Many"
        }
    );

    test.fixme(
        'Compliance summary shows nothing to a user without a Portwood permission set @card:ELG-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:ELG-002 @api @op:Eligibility.getComplianceSummary @negative @security
            // Given a volunteer "Ana Ruiz" with a Valid waiver
            // And a user with none of the PW_Coordinator, PW_Shift_Lead, PW_Event_Staff, or PW_Chapter_Coordinator permission set groups
            // When that user asks for Ana's compliance summary
            // Then the call is refused with "PW_Error_Not_Authorized" before the service runs
            // And the answer holds no items about Ana's waivers, credentials, or background checks
        }
    );

    test.fixme(
        'Eligibility compliance refuses a missing, expired, or forged session @card:ELG-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:ELG-002 @api @op:Eligibility.getMyComplianceSummary @guest @negative @security
            // Given these sessions:
            //   | session                                 |
            //   | no session                              |
            //   | a blank session                         |
            //   | an expired session                      |
            //   | a revoked session                       |
            //   | a forged session                        |
            //   | a Kiosk session without the self scope  |
            // When getMyComplianceSummary is called with each session in the table
            // Then every call answers status 401 with "PW_Error_Not_Authorized"
            // And no query runs before the session check
        }
    );

    test.fixme('Compliance summaries for 200 people in one call @card:ELG-002', { tag: '@api' }, async () => {
        // Tags: @card:ELG-002 @api @op:Eligibility.getComplianceSummary @bulk
        // Given 4 active Requirements and 200 volunteers with mixed waivers and Credentials, made by the factory
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator asks for the summary of all 200
        // Then the answer has 200 summaries, each with a badge and 4 items
        // And the call stays within 6 SOQL queries, 0 DML statements, and 1500 ms of CPU
    });
});

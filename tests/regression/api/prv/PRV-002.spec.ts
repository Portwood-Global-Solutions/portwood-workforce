// Regression script for PRV-002 (API, through the Apex REST resources): Provider slots service: checks.
// Skeleton written by tools/generators/regression from the @card:PRV-002 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-002 Provider slots service: checks', () => {
    test.fixme(
        'Start checks; volunteers without consent get the consent form first @card:PRV-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.requestBackgroundChecks
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And the Background Checks slot uses the "Demo" adapter
            // And a volunteer "Ben Ortiz" with a signed background check Authorization Form
            // And "Ava Reed" has not signed a background check Authorization Form
            // When "Sam Safety" calls ProviderSlots.requestBackgroundChecks with:
            //   """json
            //   { "request": { "contactIds": ["{Contact Ben Ortiz}", "{Contact Ava Reed}"], "packageName": "Standard County" } }
            //   """
            // Then the call returns 2 ProviderRequestResults
            // And "Ben Ortiz" has a Background Check (PW_Background_Check__c) with Status "Requested", Check Package "Standard County", and Requested On now
            // And a "Provider Request" event (PW_Provider_Request__e) is published for "Ben Ortiz"'s Background Check with Slot "Background Check" and a Correlation ID equal to its requestKey
            // And "Ava Reed" has a Background Check with Status "Consent Needed" and no Provider Request event was published for it
            // And a Message is logged for "Ava Reed" with a link to the consent form
        }
    );

    test.fixme(
        'Request background checks is refused for more than 200 people @card:PRV-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.requestBackgroundChecks @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // When "Sam Safety" calls ProviderSlots.requestBackgroundChecks with 201 contactIds and packageName "Standard County"
            // Then the call is refused with "PW_Error_Too_Many"
            // And no Background Check is saved
        }
    );

    test.fixme(
        'Request background checks is refused when the slot is not ready @card:PRV-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.requestBackgroundChecks @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And the Background Checks slot uses the "Flow" adapter with a Flow name that no longer exists
            // When "Sam Safety" calls ProviderSlots.requestBackgroundChecks for "Ben Ortiz" with packageName "Standard County"
            // Then the call is refused with "PW_Error_Prv_Slot_Not_Ready"
            // And no Provider Request event is published
        }
    );

    test.fixme('Request background checks runs in user mode @card:PRV-002', { tag: '@api' }, async () => {
        // Tags: @card:PRV-002 @api @op:ProviderSlots.requestBackgroundChecks @negative @security
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And a staff user "Una Unlisted" with no Portwood permission set
        // When "Una Unlisted" calls ProviderSlots.requestBackgroundChecks for "Ben Ortiz" with packageName "Standard County"
        // Then the call is refused
        // And no Background Check is saved
    });

    test.fixme(
        'Store background check results from Flow, an adapter, or the signed endpoint @card:PRV-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And the Background Checks slot uses the "Demo" adapter
            // And "Ben Ortiz" has a Background Check "BC-1" with Status "Requested" and requestKey "{request key 1}"
            // When the Demo adapter answers through the Record Background Check Result action (PW_RecordBackgroundCheckResultAction) with:
            //   """json
            //   { "results": [ { "requestKey": "{request key 1}", "checkId": "{Background Check BC-1}", "status": "Clear", "completedOn": "{today}", "expiresOn": "{2 years from today}", "providerReference": "DEMO-BC-0001" } ] }
            //   """
            // Then the call returns 1 RecordResult with success true
            // And Background Check "BC-1" has:
            //   | field                                   | value              |
            //   | Status (PW_Status__c)                   | Clear              |
            //   | Completed On (PW_Completed_On__c)       | today              |
            //   | Expires On (PW_Expires_On__c)           | 2 years from today |
            //   | Provider Reference (PW_Provider_Ref__c) | DEMO-BC-0001       |
            // And Background Check "BC-1" holds no report text and no report link
        }
    );

    test.fixme(
        'The signed result endpoint stores a result with a valid signature @card:PRV-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @op:ProviderSlots.recordGifts @op:ProviderSlots.recordPaymentResults @op:ProviderSlots.recordPayoutResults
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And the signed result endpoint is turned on with a shared secret
            // And "Ben Ortiz" has a Background Check "BC-1" with Status "Requested" and requestKey "{request key 1}"
            // When the demo provider posts a Clear result for "BC-1" to PW_ProviderResultResource with a current timestamp signed with the shared secret
            // Then the answer is HTTP 200 with 1 RecordResult with success true
            // And Background Check "BC-1" has Status "Clear"
        }
    );

    test.fixme(
        'The signed result endpoint rejects a call without a valid signature @card:PRV-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @op:ProviderSlots.recordGifts @op:ProviderSlots.recordPaymentResults @op:ProviderSlots.recordPayoutResults @negative @security
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And "Ben Ortiz" has a Background Check "BC-1" with Status "Requested" and requestKey "{request key 1}"
            // And these cases, each tried on its own:
            //   | endpoint state                                              | signature                                         |
            //   | the signed result endpoint is turned off                    | a timestamp signed with the shared secret         |
            //   | the signed result endpoint is turned on with a shared secret | no signature                                      |
            //   | the signed result endpoint is turned on with a shared secret | a timestamp signed with a different secret        |
            //   | the signed result endpoint is turned on with a shared secret | a timestamp from 1 hour ago signed with the shared secret |
            // And the case's endpoint state
            // When a caller posts a Clear result for "BC-1" to PW_ProviderResultResource with the case's signature
            // Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
            // And Background Check "BC-1" still has Status "Requested"
        }
    );

    test.fixme(
        "Record background check results is refused: That result doesn't match any request Portwood sent @card:PRV-002",
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @system @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And "Ben Ortiz" has a Background Check "BC-1" with Status "Requested" and requestKey "{request key 1}"
            // When the system calls ProviderSlots.recordBackgroundCheckResults with a Clear result for "BC-1" and requestKey "not-a-real-request"
            // Then the RecordResult has success false and errorKey "PW_Error_Prv_Unknown_Request"
            // And Background Check "BC-1" still has Status "Requested"
        }
    );

    test.fixme(
        'Record background check results is refused: That result was already recorded @card:PRV-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @system @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And "Ben Ortiz" has a Background Check "BC-1" with requestKey "{request key 1}" whose Clear result with Provider Reference "DEMO-BC-0001" was already recorded
            // When the system calls ProviderSlots.recordBackgroundCheckResults with the same result again
            // Then the RecordResult has success false and errorKey "PW_Error_Prv_Replayed_Result"
            // And Background Check "BC-1" is unchanged
        }
    );

    test.fixme(
        'Record background check results is refused when consent is missing @card:PRV-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @system @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And "Ava Reed" has a Background Check "BC-2" with Status "Consent Needed" and requestKey "{request key 2}"
            // When the system calls ProviderSlots.recordBackgroundCheckResults with a Clear result for "BC-2" and requestKey "{request key 2}"
            // Then the RecordResult has success false and errorKey "PW_Error_Prv_Consent_Missing"
            // And Background Check "BC-2" still has Status "Consent Needed"
        }
    );

    test.fixme('One bad result does not stop the others @card:PRV-002', { tag: '@api' }, async () => {
        // Tags: @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @system
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And 3 Background Checks with Status "Requested" and known requestKeys
        // When the system calls ProviderSlots.recordBackgroundCheckResults with Clear results for all 3, the second with an unknown requestKey
        // Then the call returns 3 RecordResults: success, failure with "PW_Error_Prv_Unknown_Request", success
        // And the first and third Background Checks have Status "Clear"
    });

    test.fixme(
        'Record background check results is refused for more than 200 results @card:PRV-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @system @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // When the system calls ProviderSlots.recordBackgroundCheckResults with 201 results
            // Then the call is refused with "PW_Error_Too_Many"
        }
    );

    test.fixme('Store 200 background check results in one call @card:PRV-002', { tag: '@api' }, async () => {
        // Tags: @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @system @bulk
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And 200 Background Checks with Status "Requested" and known requestKeys
        // When the system calls ProviderSlots.recordBackgroundCheckResults with a Clear result for each
        // Then the call returns 200 RecordResults with success true
        // And the call uses at most 2 SOQL queries, 2 DML statements, and 1500 ms of CPU
    });

    test.fixme(
        'Checks for the Safety Officer, the ones needing review first @card:PRV-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.listBackgroundChecks
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And these Background Checks:
            //   | Person    | Status       |
            //   | Ava Reed  | Clear        |
            //   | Ben Ortiz | Needs Review |
            //   | Cy Lane   | In Progress  |
            // When "Sam Safety" calls ProviderSlots.listBackgroundChecks with:
            //   """json
            //   { "statuses": [] }
            //   """
            // Then the call returns 3 BackgroundCheckViews
            // And the first BackgroundCheckView is "Ben Ortiz" with status "Needs Review"
        }
    );

    test.fixme('List 200 background checks in one call @card:PRV-002', { tag: '@api' }, async () => {
        // Tags: @card:PRV-002 @api @op:ProviderSlots.listBackgroundChecks @bulk
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And 200 Background Checks with mixed Status
        // When "Sam Safety" calls ProviderSlots.listBackgroundChecks with no status filter
        // Then the call returns 200 BackgroundCheckViews with every "Needs Review" check before the others
        // And the call uses at most 1 SOQL query, 0 DML statements, and 500 ms of CPU
    });

    test.fixme(
        'The Safety Officer clears a check or starts the adverse-action steps with their waiting period @card:PRV-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.reviewBackgroundCheck
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And "Ben Ortiz" has a Background Check "BC-1" with Status "Needs Review"
            // When "Sam Safety" calls ProviderSlots.reviewBackgroundCheck with:
            //   """json
            //   { "review": { "checkId": "{Background Check BC-1}", "outcome": "Pre-Adverse Notice", "note": "Record from another county needs a second look." } }
            //   """
            // Then the call succeeds and returns a BackgroundCheckView with a nextStepDue after the waiting period
            // And Background Check "BC-1" has Reviewed By "Sam Safety" and Decision Note "Record from another county needs a second look."
            // And a pre-adverse notice Message is logged for "Ben Ortiz" with Related Record ID set to "BC-1"
        }
    );

    test.fixme('The Safety Officer clears a check that needed review @card:PRV-002', { tag: '@api' }, async () => {
        // Tags: @card:PRV-002 @api @op:ProviderSlots.reviewBackgroundCheck
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And "Ben Ortiz" has a Background Check "BC-1" with Status "Needs Review"
        // When "Sam Safety" calls ProviderSlots.reviewBackgroundCheck with outcome "Clear" for "BC-1"
        // Then Background Check "BC-1" has Status "Clear" and Reviewed By "Sam Safety"
    });

    test.fixme('Adverse action is refused before the waiting period ends @card:PRV-002', { tag: '@api' }, async () => {
        // Tags: @card:PRV-002 @api @op:ProviderSlots.reviewBackgroundCheck @negative
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And "Ben Ortiz" has a Background Check "BC-1" whose pre-adverse notice was sent today
        // When "Sam Safety" calls ProviderSlots.reviewBackgroundCheck with outcome "Adverse Action" for "BC-1"
        // Then the call is refused with "PW_Error_Prv_Waiting_Period"
        // And Background Check "BC-1" keeps its Status
    });

    test.fixme(
        'Review background check is refused for an Id that is not a check @card:PRV-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.reviewBackgroundCheck @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // When "Sam Safety" calls ProviderSlots.reviewBackgroundCheck with the Id of a deleted Background Check and outcome "Clear"
            // Then the call is refused with "PW_Error_Not_Found"
        }
    );
});

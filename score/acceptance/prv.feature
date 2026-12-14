# Acceptance scenarios for the Provider Slots module (PRV).
# Contract: score/contracts/provider-slots.yaml. Cards: score/tasks/prv.yaml.
# Tags and step conventions: score/acceptance/README.md.
#
# Portwood never calls an outside service. When a slot needs outside work it saves an Outgoing
# Provider Request, which Portwood publishes, signed, as a Provider Request event
# (PW_Provider_Request__e) from the outbox's change-event trigger as the Automated Process user (A32, A33);
# results come back only through the
# slot's invocable action. There is no inbound endpoint and no shared secret. Every scenario
# here runs inside the org: the "Demo" adapter imitates a provider by answering the request event
# with the slot's result action. Manual entry always works.

@module:prv
Feature: Provider slots for background checks, payments, donations, and stipends
  Each slot names its adapter: Manual by default, a Flow, an Apex class, Event Only, or the Demo
  adapter. Admins pick one and send a test request. Safety officers order and review background
  checks, paid registrations are confirmed by payment results, gifts are stored, and approved
  stipends and expense claims are gathered into payout batches with a CSV for the org's payment tool.

  # ---------------------------------------------------------------------------
  # PRV-001: Slots part (PW_ProviderSlotsSlotsService)
  # ---------------------------------------------------------------------------

  @card:PRV-001 @api @op:ProviderSlots.getSlotStatuses
  Scenario: Each slot's adapter and whether it is ready
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And the Background Checks slot uses the "Demo" adapter
    When "Adrian Admin" calls ProviderSlots.getSlotStatuses
    Then the call succeeds and returns these SlotStatuses:
      | slot              | adapterKind | ready |
      | Background Check  | Demo        | true  |
      | Payment           | Manual      | true  |
      | Donation          | Manual      | true  |
      | Stipend           | Manual      | true  |

  @card:PRV-001 @api @op:ProviderSlots.getSlotStatuses @negative @security
  Scenario: Get slot statuses runs in user mode
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And a staff user "Una Unlisted" with no Portwood permission set
    When "Una Unlisted" calls ProviderSlots.getSlotStatuses
    Then the call returns no rows or is refused

  @card:PRV-001 @api @op:ProviderSlots.configureSlot @op:ProviderSlots.getSlotStatuses
  Scenario: Pick a slot's adapter; saving checks that the Flow or class exists
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And an active autolaunched Flow "Demo_Background_Check_Adapter" is in the org
    When "Adrian Admin" calls ProviderSlots.configureSlot with:
      """json
      { "input": { "slot": "Background Check", "adapterKind": "Flow", "adapterName": "Demo_Background_Check_Adapter" } }
      """
    Then the call succeeds and returns a SlotStatus with adapterKind "Flow", adapterName "Demo_Background_Check_Adapter", and ready true
    And ProviderSlots.getSlotStatuses then shows the Background Checks slot on the Flow adapter

  @card:PRV-001 @api @op:ProviderSlots.configureSlot @negative
  Scenario: Configure slot is refused: Portwood can't find that Flow or Apex class. Check the name
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    When "Adrian Admin" calls ProviderSlots.configureSlot with:
      """json
      { "input": { "slot": "Payment", "adapterKind": "Apex", "adapterName": "NoSuchPaymentAdapter" } }
      """
    Then the call is refused with "PW_Error_Prv_Bad_Adapter"
    And the Payments slot still uses the Manual adapter

  @card:PRV-001 @api @op:ProviderSlots.configureSlot @negative
  Scenario: Configure slot is refused when an answer is missing
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And these cases, each tried on its own:
      | slot              | kind      | name |
      | Background Check  | Flow      |      |
      | Payment           | Apex      |      |
      | Coffee            | Manual    |      |
      | Stipend           | Telepathy |      |
    When "Adrian Admin" calls ProviderSlots.configureSlot with slot the case's slot, adapterKind the case's kind, and adapterName the case's name
    Then the call is refused with "PW_Error_Validation"
    And the slot keeps its adapter

  @card:PRV-001 @api @op:ProviderSlots.sendTestRequest
  Scenario: Send a test request through a slot and report whether a result came back
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And the Background Checks slot uses the "Demo" adapter
    When "Adrian Admin" calls ProviderSlots.sendTestRequest with slot "Background Check"
    Then an Outgoing Provider Request (PW_Provider_Outbox__c) is saved, and once publishProviderRequests runs a signed "Provider Request" event (PW_Provider_Request__e) is published with:
      | field                      | value            |
      | Slot (PW_Slot__c)          | Background Check |
      | Adapter Name (PW_Adapter_Name__c) | Demo      |
      | Action (PW_Action__c)      | Test             |
    And the call returns a SlotStatus with ready true and lastTestAt now
    And no Background Check record is created or changed by the test

  @card:PRV-001 @api @op:ProviderSlots.sendTestRequest @negative
  Scenario: Send test request is refused: This provider isn't set up yet. Finish the Plug in a provider steps
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And the Payments slot uses the "Apex" adapter with a class name that no longer exists
    When "Adrian Admin" calls ProviderSlots.sendTestRequest with slot "Payment"
    Then the call is refused with "PW_Error_Prv_Slot_Not_Ready"
    And no Provider Request event is published

  @card:PRV-001 @api @op:ProviderSlots.recordGifts @system
  Scenario: Store gifts from the donation slot
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    When the system calls ProviderSlots.recordGifts through the Record Gift Flow action (PW_RecordGiftAction) with:
      """json
      { "gifts": [ { "contactId": "{Contact Ava Reed}", "amount": 50.00, "giftDate": "{today}", "providerReference": "DEMO-GIFT-0001" } ] }
      """
    Then the call returns 1 RecordResult with success true
    And one Gift (PW_Gift__c) is saved with:
      | field                                   | value          |
      | Donor (PW_Contact__c)                   | Ava Reed       |
      | Amount (PW_Amount__c)                   | 50.00          |
      | Gift Date (PW_Gift_Date__c)             | today          |
      | Status (PW_Status__c)                   | Received       |
      | Provider Reference (PW_Provider_Ref__c) | DEMO-GIFT-0001 |

  @card:PRV-001 @api @op:ProviderSlots.recordGifts @system @negative
  Scenario: Record gifts is refused for a gift already recorded
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And a Gift for "Ava Reed" with Provider Reference "DEMO-GIFT-0001"
    When the system calls ProviderSlots.recordGifts with a gift for "Ava Reed" with providerReference "DEMO-GIFT-0001"
    Then the RecordResult for that gift has success false and errorKey "PW_Error_Prv_Replayed_Result"
    And "Ava Reed" still has exactly one Gift with Provider Reference "DEMO-GIFT-0001"

  @card:PRV-001 @api @op:ProviderSlots.recordGifts @system @negative
  Scenario: Record gifts is refused for more than 200 gifts
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    When the system calls ProviderSlots.recordGifts with 201 gifts
    Then the call is refused with "PW_Error_Too_Many"
    And no Gift is saved

  @card:PRV-001 @api @op:ProviderSlots.recordGifts @system @bulk
  Scenario: Store 200 gifts in one call
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And 200 volunteers
    When the system calls ProviderSlots.recordGifts with one gift for each of the 200 volunteers, each with its own providerReference
    Then the call returns 200 RecordResults with success true
    And 200 Gifts are saved
    And the call uses at most 2 SOQL queries, 1 DML statement, and 1000 ms of CPU

  @card:PRV-001 @api @op:ProviderSlots.getGiveLink @public
  Scenario: The org's donation link for the Give button, or none when the slot is off
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And the Donations slot uses the "Demo" adapter with the donation link "https://give.example.org/riverside"
    When a visitor with no session posts to portwood/v1/provider-slots/getGiveLink with no session field
    Then the answer is HTTP 200 with the string "https://give.example.org/riverside"
    And the answer carries no other field

  @card:PRV-001 @api @op:ProviderSlots.getGiveLink @public
  Scenario: The Give link is empty when the donation slot is off
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And the Donations slot has no active adapter
    When a visitor with no session posts to portwood/v1/provider-slots/getGiveLink with no session field
    Then the answer is HTTP 200 with no link

  # ---------------------------------------------------------------------------
  # PRV-002: Checks part (PW_ProviderSlotsChecksService)
  # ---------------------------------------------------------------------------

  @card:PRV-002 @api @op:ProviderSlots.requestBackgroundChecks
  Scenario: Start checks; volunteers without consent get the consent form first
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And the Background Checks slot uses the "Demo" adapter
    And a volunteer "Ben Ortiz" with a signed background check Authorization Form
    And "Ava Reed" has not signed a background check Authorization Form
    When "Sam Safety" calls ProviderSlots.requestBackgroundChecks with:
      """json
      { "request": { "contactIds": ["{Contact Ben Ortiz}", "{Contact Ava Reed}"], "packageName": "Standard County" } }
      """
    Then the call returns 2 ProviderRequestResults
    And "Ben Ortiz" has a Background Check (PW_Background_Check__c) with Check Package "Standard County", which has Status "Requested" and Requested On set once its request is sent
    And an Outgoing Provider Request is saved for "Ben Ortiz"'s Background Check with Slot "Background Check", Action "Order", and a Correlation ID equal to its requestKey, and publishProviderRequests sends it (A32)
    And "Ava Reed" has a Background Check with Status "Consent Needed" and no Outgoing Provider Request was saved for it
    And a Message is logged for "Ava Reed" with a link to the consent form

  @card:PRV-002 @api @op:ProviderSlots.requestBackgroundChecks @negative
  Scenario: Request background checks is refused for more than 200 people
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    When "Sam Safety" calls ProviderSlots.requestBackgroundChecks with 201 contactIds and packageName "Standard County"
    Then the call is refused with "PW_Error_Too_Many"
    And no Background Check is saved

  @card:PRV-002 @api @op:ProviderSlots.requestBackgroundChecks @negative
  Scenario: Request background checks is refused when the slot is not ready
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And the Background Checks slot uses the "Flow" adapter with a Flow name that no longer exists
    When "Sam Safety" calls ProviderSlots.requestBackgroundChecks for "Ben Ortiz" with packageName "Standard County"
    Then the call is refused with "PW_Error_Prv_Slot_Not_Ready"
    And no Provider Request event is published

  @card:PRV-002 @api @op:ProviderSlots.requestBackgroundChecks @negative @security
  Scenario: Request background checks runs in user mode
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And a staff user "Una Unlisted" with no Portwood permission set
    When "Una Unlisted" calls ProviderSlots.requestBackgroundChecks for "Ben Ortiz" with packageName "Standard County"
    Then the call is refused
    And no Background Check is saved

  @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults
  Scenario: Store background check results from Flow or an adapter
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And the Background Checks slot uses the "Demo" adapter
    And "Ben Ortiz" has a Background Check "BC-1" with Status "Requested" and requestKey "{request key 1}"
    When the Demo adapter answers through the Record Background Check Result action (PW_RecordBackgroundCheckResultAction) with:
      """json
      { "results": [ { "requestKey": "{request key 1}", "checkId": "{Background Check BC-1}", "status": "Clear", "completedOn": "{today}", "expiresOn": "{2 years from today}", "providerReference": "DEMO-BC-0001" } ] }
      """
    Then the call returns 1 RecordResult with success true
    And Background Check "BC-1" has:
      | field                                   | value              |
      | Status (PW_Status__c)                   | Clear              |
      | Completed On (PW_Completed_On__c)       | today              |
      | Expires On (PW_Expires_On__c)           | 2 years from today |
      | Provider Reference (PW_Provider_Ref__c) | DEMO-BC-0001       |
    And Background Check "BC-1" keeps only its status, dates, Provider Reference, and Request ID from the provider, and has no field for a report or its summary

  @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @negative @security
  Scenario: There is no web endpoint for provider results
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And "Ben Ortiz" has a Background Check "BC-1" with Status "Requested" and requestKey "{request key 1}"
    When a visitor with no session posts a Clear result for "BC-1" to portwood/v1/provider-slots/recordBackgroundCheckResults
    Then the answer is HTTP 404
    And Background Check "BC-1" still has Status "Requested"
    And no Portwood Settings field or Provider Adapter field holds a shared secret

  @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @system @negative
  Scenario: Record background check results is refused: That result doesn't match any request Portwood sent
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And "Ben Ortiz" has a Background Check "BC-1" with Status "Requested" and requestKey "{request key 1}"
    When the system calls ProviderSlots.recordBackgroundCheckResults with a Clear result for "BC-1" and requestKey "not-a-real-request"
    Then the RecordResult has success false and errorKey "PW_Error_Prv_Unknown_Request"
    And Background Check "BC-1" still has Status "Requested"

  @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @system @negative
  Scenario: Record background check results is refused: That result was already recorded
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And "Ben Ortiz" has a Background Check "BC-1" with requestKey "{request key 1}" whose Clear result with Provider Reference "DEMO-BC-0001" was already recorded
    When the system calls ProviderSlots.recordBackgroundCheckResults with the same result again
    Then the RecordResult has success false and errorKey "PW_Error_Prv_Replayed_Result"
    And Background Check "BC-1" is unchanged

  @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @system @negative
  Scenario: Record background check results is refused when consent is missing
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And "Ava Reed" has a Background Check "BC-2" with Status "Consent Needed" and requestKey "{request key 2}"
    When the system calls ProviderSlots.recordBackgroundCheckResults with a Clear result for "BC-2" and requestKey "{request key 2}"
    Then the RecordResult has success false and errorKey "PW_Error_Prv_Consent_Missing"
    And Background Check "BC-2" still has Status "Consent Needed"

  @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @system
  Scenario: One bad result does not stop the others
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And 3 Background Checks with Status "Requested" and known requestKeys
    When the system calls ProviderSlots.recordBackgroundCheckResults with Clear results for all 3, the second with an unknown requestKey
    Then the call returns 3 RecordResults: success, failure with "PW_Error_Prv_Unknown_Request", success
    And the first and third Background Checks have Status "Clear"

  @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @system @negative
  Scenario: Record background check results is refused for more than 200 results
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    When the system calls ProviderSlots.recordBackgroundCheckResults with 201 results
    Then the call is refused with "PW_Error_Too_Many"

  @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @system @bulk
  Scenario: Store 200 background check results in one call
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And 200 Background Checks with Status "Requested" and known requestKeys
    When the system calls ProviderSlots.recordBackgroundCheckResults with a Clear result for each
    Then the call returns 200 RecordResults with success true
    And the call uses at most 2 SOQL queries, 2 DML statements, and 1500 ms of CPU

  @card:PRV-002 @api @op:ProviderSlots.listBackgroundChecks
  Scenario: Checks for the Safety Officer, the ones needing review first
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And these Background Checks:
      | Person    | Status       |
      | Ava Reed  | Clear        |
      | Ben Ortiz | Needs Review |
      | Cy Lane   | In Progress  |
    When "Sam Safety" calls ProviderSlots.listBackgroundChecks with:
      """json
      { "statuses": [] }
      """
    Then the call returns 3 BackgroundCheckViews
    And the first BackgroundCheckView is "Ben Ortiz" with status "Needs Review"

  @card:PRV-002 @api @op:ProviderSlots.listBackgroundChecks @bulk
  Scenario: List 200 background checks in one call
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And 200 Background Checks with mixed Status
    When "Sam Safety" calls ProviderSlots.listBackgroundChecks with no status filter
    Then the call returns 200 BackgroundCheckViews with every "Needs Review" check before the others
    And the call uses at most 1 SOQL query, 0 DML statements, and 500 ms of CPU

  @card:PRV-002 @api @op:ProviderSlots.reviewBackgroundCheck
  Scenario: The Safety Officer clears a check or starts the adverse-action steps with their waiting period
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And "Ben Ortiz" has a Background Check "BC-1" with Status "Needs Review"
    When "Sam Safety" calls ProviderSlots.reviewBackgroundCheck with:
      """json
      { "review": { "checkId": "{Background Check BC-1}", "outcome": "Pre-Adverse Notice", "note": "Record from another county needs a second look." } }
      """
    Then the call succeeds and returns a BackgroundCheckView with noticeSentOn today and nextStepDue 5 days from today (Days to Wait After Notice)
    And Background Check "BC-1" has Status "Needs Review", Pre-Adverse Notice Sent On (PW_Notice_Sent_On__c) today, Reviewed By "Sam Safety", and Decision Note "Record from another county needs a second look."
    And a Message with template PW_Check_Pre_Adverse_Notice is logged for "Ben Ortiz" with Related Record ID set to "BC-1"

  @card:PRV-002 @api @op:ProviderSlots.reviewBackgroundCheck
  Scenario: The Safety Officer clears a check that needed review
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And "Ben Ortiz" has a Background Check "BC-1" with Status "Needs Review"
    When "Sam Safety" calls ProviderSlots.reviewBackgroundCheck with outcome "Clear" for "BC-1"
    Then Background Check "BC-1" has Status "Clear" and Reviewed By "Sam Safety"

  @card:PRV-002 @api @op:ProviderSlots.reviewBackgroundCheck @negative
  Scenario: Adverse action is refused before the waiting period ends
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And "Ben Ortiz" has a Background Check "BC-1" whose pre-adverse notice was sent today
    When "Sam Safety" calls ProviderSlots.reviewBackgroundCheck with outcome "Adverse Action" for "BC-1"
    Then the call is refused with "PW_Error_Prv_Waiting_Period"
    And Background Check "BC-1" keeps its Status

  @card:PRV-002 @api @op:ProviderSlots.reviewBackgroundCheck @negative
  Scenario: Review background check is refused for an Id that is not a check
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    When "Sam Safety" calls ProviderSlots.reviewBackgroundCheck with the Id of a deleted Background Check and outcome "Clear"
    Then the call is refused with "PW_Error_Not_Found"

  # ---------------------------------------------------------------------------
  # PRV-003: Payments part (PW_ProviderSlotsPaymentsService)
  # ---------------------------------------------------------------------------

  @card:PRV-003 @api @op:ProviderSlots.requestCheckout @system
  Scenario: Publish a checkout request for paid registrations
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And the Payments slot uses the "Demo" adapter
    And an Event "Spring Gala" with a Ticket Type "Dinner" with Price 40.00
    And "Ava Reed" has a Registration "R-1" for "Spring Gala" with Ticket Type "Dinner", Amount Due 40.00, and Payment Status "Pending"
    When the system calls ProviderSlots.requestCheckout with:
      """json
      { "registrationIds": ["{Registration R-1}"] }
      """
    Then the call returns 1 ProviderRequestResult with published false
    And one Payment (PW_Payment__c) is saved with Registration "R-1", For "Registration", Amount 40.00, Status "Pending", Request ID equal to the requestKey, and Request Sent On blank
    And no "Provider Request" event (PW_Provider_Request__e) is published by this call: the flow sends it (PRV-013)

  @card:PRV-003 @api @op:ProviderSlots.requestCheckout @system @negative
  Scenario: Request checkout is refused when the slot is not ready
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And the Payments slot uses the "Apex" adapter with a class name that no longer exists
    When the system calls ProviderSlots.requestCheckout for Registration "R-1"
    Then the call is refused with "PW_Error_Prv_Slot_Not_Ready"
    And no Payment is saved

  @card:PRV-003 @api @op:ProviderSlots.requestCheckout @system @negative
  Scenario: Request checkout is refused for more than 200 registrations
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    When the system calls ProviderSlots.requestCheckout with 201 registrationIds
    Then the call is refused with "PW_Error_Too_Many"

  @card:PRV-003 @api @op:ProviderSlots.requestCheckout @system @bulk
  Scenario: Publish 200 checkout requests in one call
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And the Payments slot uses the "Demo" adapter
    And 200 Registrations with Amount Due 40.00 and Payment Status "Pending"
    When the system calls ProviderSlots.requestCheckout with all 200 registrationIds
    Then 200 Payments are saved with Status "Pending", each with its own Request ID, and no event is published by this call
    And the call uses at most 3 SOQL queries, 2 DML statements, and 1500 ms of CPU

  @card:PRV-013 @api @op:ProviderSlots.publishProviderRequests @system @security
  Scenario: A saved provider request goes out from the change-event trigger as the Automated Process user, signed
    Given the Payments slot uses the "Demo" adapter
    And no session
    When anyone books one paid ticket on the portal, which saves a Pending Payment "P-1" with a Request ID and an Outgoing Provider Request for it
    And the change event for that Outgoing Provider Request reaches PW_ProviderOutboxChangeTrigger
      """
      PW_Provider_Outbox__c (PW_Correlation_Id__c, PW_Sent_On__c, PW_Attempts__c); PW_Payment__c (PW_Request_Sent_On__c); PW_Provider_Request__e (PW_Signature__c)
      """
    Then one PW_Provider_Request__e is published by the Automated Process user, with Slot "Payment", Record ID of "P-1", and its Request ID as Correlation ID
    And PW_ProviderRequestSigner.isValid is true for it, and false once any of its fields is changed
    And the Outgoing Provider Request has Sent On set, and "P-1" has Request Sent On set
    And the site guest has no Create on PW_Provider_Request__e

  @card:PRV-013 @api @op:ProviderSlots.retryProviderRequests @system @negative
  Scenario: The hourly job has provider requests the trigger missed sent again, once
    Given an Outgoing Provider Request "Q-2" for a Pending Payment, saved 20 minutes ago, with Sent On blank and Send Attempts 0
    And an Outgoing Provider Request "Q-3" with Sent On set an hour ago
    And an Outgoing Provider Request "Q-4", unsent, with Send Attempts 5
    When PW_ProviderRequestJob runs
    Then "Q-2" has Send Attempts 1, and its change event has the trigger publish exactly one PW_Provider_Request__e for it
    And the job itself publishes nothing
    And "Q-3" is unchanged, and "Q-4" has Send Attempts 6 and was logged only once, at its fifth attempt

  @card:PRV-013 @api @security
  Scenario: The package never turns on Change Data Capture by itself
    Given the package folders force-app/core and force-app/portal
    When the repository checks run
    Then neither folder holds a PlatformEventChannelMember
    And force-app/scratch-only, which sfdx-project.json lists with no package, holds the one for Outgoing Provider Request

  @card:PRV-013 @api @op:ProviderSlots.publishProviderRequests @system @bulk
  Scenario: Send 200 saved provider requests in one call
    Given the Payments, Background Checks, and Stipends slots use the "Demo" adapter
    And 200 unsent Outgoing Provider Requests for Pending Payments, Background Checks waiting to be ordered, and Pending Payouts of an approved batch
    When the system calls ProviderSlots.publishProviderRequests with all 200 requestIds
    Then the answer is 200, and 200 signed Provider Request events are published
    And each Payment has Request Sent On, each Background Check has Status "Requested" and Requested On, and each Payout has Status "Sent"
    And the call uses at most 5 SOQL queries, 4 DML statements, and 2000 ms of CPU

  @card:PRV-013 @api @negative @security
  Scenario: No person can create or read a Provider Request event
    Given staff users with the "Portwood Admin", "Portwood Coordinator", "Portwood Safety Officer", and "Portwood Event Staff" permission set groups, and a portal login
    When each of them posts to sobjects/PW_Provider_Request__e with Slot "Stipend", a made-up Record ID and Correlation ID, and details {"amount":5000}
    Then each is refused for lack of access, and no event is published
    And none of them can subscribe to or query PW_Provider_Request__e
    And no Portwood permission set grants Create or Read on PW_Provider_Request__e

  @card:PRV-003 @api @op:ProviderSlots.recordPaymentResults
  Scenario: Store payment results and confirm or release the registrations
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And "Ava Reed" has a Registration "R-1" with Payment Status "Pending" and a Payment with requestKey "{request key 1}"
    And "Ben Ortiz" has a Registration "R-2" with Payment Status "Pending" and a Payment with requestKey "{request key 2}"
    When the Demo adapter answers through the Record Payment action (PW_RecordPaymentAction) with:
      """json
      { "results": [
          { "requestKey": "{request key 1}", "registrationId": "{Registration R-1}", "status": "Paid", "amount": 40.00, "providerReference": "DEMO-PAY-0001" },
          { "requestKey": "{request key 2}", "registrationId": "{Registration R-2}", "status": "Failed", "amount": 40.00, "providerReference": "DEMO-PAY-0002" }
      ] }
      """
    Then the call returns 2 RecordResults with success true
    And Registration "R-1" has Payment Status "Paid", Status "Registered", and Payment Reference "DEMO-PAY-0001"
    And the Payment for "R-1" has Status "Paid" and Paid On now
    And Registration "R-2" has Payment Status "Failed" and its spot is released
    And a receipt Message is logged for "Ava Reed" with Related Record ID set to "R-1"

  @card:PRV-003 @api @op:ProviderSlots.recordPaymentResults @system
  Scenario: Record payment results refuses unknown and repeated results
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And these cases, each tried on its own:
      | state                                | key                | labelKey                     |
      | with Status "Pending"                | not-a-real-request | PW_Error_Prv_Unknown_Request |
      | whose Paid result was already stored | {request key 1}    | PW_Error_Prv_Replayed_Result |
    And "Ava Reed" has a Registration "R-1" and a Payment with requestKey "{request key 1}" the case's state
    When the system calls ProviderSlots.recordPaymentResults with a Paid result for "R-1" and requestKey the case's key
    Then the RecordResult has success false and errorKey the case's labelKey
    And Registration "R-1" is unchanged

  @card:PRV-003 @api @op:ProviderSlots.recordPaymentResults @system @bulk
  Scenario: Store 200 payment results in one call
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And 200 Registrations each with a Pending Payment and a known requestKey
    When the system calls ProviderSlots.recordPaymentResults with a Paid result for each
    Then the call returns 200 RecordResults with success true
    And the call uses at most 3 SOQL queries, 3 DML statements, and 1500 ms of CPU

  # ---------------------------------------------------------------------------
  # PRV-004: Stipends part (PW_ProviderSlotsStipendsService)
  # ---------------------------------------------------------------------------

  @card:PRV-004 @api @op:ProviderSlots.submitMyExpenseClaim @guest
  Scenario: The signed-in volunteer claims mileage or an expense with a receipt photo
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And Portwood Settings Stipends On is checked
    And a Stipend Rule "Driver mileage" with Paid By "Per Mile" and Rate 0.50
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/provider-slots/submitMyExpenseClaim with:
      """json
      { "claim": { "kind": "Mileage", "claimDate": "{yesterday}", "miles": 24, "description": "Food delivery route", "receipt": { "fileName": "odometer.jpg", "fileBase64": "{small jpeg}" } } }
      """
    Then the answer is HTTP 200 with an ExpenseClaimView whose kind is "Mileage" and status is "Submitted"
    And one Expense Claim (PW_Expense_Claim__c) is saved with:
      | field                                     | value               |
      | Person (PW_Contact__c)                    | Ava Reed            |
      | Category (PW_Category__c)                 | Mileage             |
      | Date (PW_Spent_On__c)                     | yesterday           |
      | Miles (PW_Miles__c)                       | 24                  |
      | What For (PW_Description__c)              | Food delivery route |
      | Status (PW_Status__c)                     | Submitted           |
    And the Expense Claim's Receipt File ID points at a saved file "odometer.jpg"

  @card:PRV-004 @api @op:ProviderSlots.submitMyExpenseClaim @guest @negative
  Scenario: Submit my expense claim is refused when an answer is missing or wrong
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And Portwood Settings Stipends On is checked
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    And these cases, each tried on its own:
      | problem                                          |
      | kind is "Supplies" and there is no receipt       |
      | kind is "Supplies" and amount is missing         |
      | kind is "Mileage" and miles is missing           |
      | amount is -10                                    |
      | claimDate is 5 days from today                   |
      | the receipt file is larger than 2 MB             |
    When "Ava Reed" posts to portwood/v1/provider-slots/submitMyExpenseClaim with a claim where the case's problem
    Then the answer is HTTP 400 with label key "PW_Error_Validation"
    And no Expense Claim is saved

  @card:PRV-004 @api @op:ProviderSlots.submitMyExpenseClaim @guest @negative
  Scenario: Submit my expense claim is refused when stipends are turned off
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And Portwood Settings Stipends On is not checked
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/provider-slots/submitMyExpenseClaim with a complete mileage claim
    Then the answer is HTTP 400 with label key "PW_Error_Feature_Off"
    And no Expense Claim is saved

  @card:PRV-004 @api @op:ProviderSlots.submitMyExpenseClaim @guest @negative @security
  Scenario: ProviderSlots stipends refuses a missing, expired, or forged session
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And Portwood Settings Stipends On is checked
    And these cases, each tried on its own:
      | session                                                                   |
      | no session                                                                |
      | a blank session                                                           |
      | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
      | a portal session with Sign-In Type "Magic Link" that was revoked          |
      | a forged session key that matches no Portal Session                       |
      | a portal session with Sign-In Type "Kiosk" (no self scope)                |
    And "Ava Reed" has the case's session
    When the portal posts to portwood/v1/provider-slots/submitMyExpenseClaim with that session and a complete mileage claim
    Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
    And no query ran in the ProviderSlots service
    And no Expense Claim or file is saved

  @card:PRV-004 @api @op:ProviderSlots.submitMyExpenseClaim @guest @negative @security
  Scenario: A volunteer cannot claim against someone else's assignment
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And Portwood Settings Stipends On is checked
    And a volunteer "Ben Ortiz" with an Assignment "A-9" on a Shift that ended yesterday
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/provider-slots/submitMyExpenseClaim with a complete mileage claim that names Assignment "A-9"
    Then the answer is HTTP 404 with label key "PW_Error_Not_Found"
    And no Expense Claim is saved

  @card:PRV-004 @api @op:ProviderSlots.listExpenseClaims
  Scenario: Claims waiting for approval
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And these Expense Claims:
      | Person    | Category | Amount | Status    |
      | Ava Reed  | Mileage  | 12.00  | Submitted |
      | Ben Ortiz | Supplies | 30.00  | Submitted |
      | Cy Lane   | Meals    | 15.00  | Approved  |
    When "Casey Coordinator" calls ProviderSlots.listExpenseClaims with:
      """json
      { "statuses": ["Submitted"] }
      """
    Then the call returns 2 ExpenseClaimViews, for "Ava Reed" and "Ben Ortiz"

  @card:PRV-004 @api @op:ProviderSlots.listExpenseClaims @negative @security
  Scenario: List expense claims runs in user mode
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And a staff user "Una Unlisted" with no Portwood permission set
    And 3 Expense Claims with Status "Submitted"
    When "Una Unlisted" calls ProviderSlots.listExpenseClaims with statuses ["Submitted"]
    Then the call returns no rows or is refused

  @card:PRV-004 @api @op:ProviderSlots.listExpenseClaims @bulk
  Scenario: List 200 expense claims in one call
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And 200 Expense Claims with Status "Submitted"
    When "Casey Coordinator" calls ProviderSlots.listExpenseClaims with statuses ["Submitted"]
    Then the call returns 200 ExpenseClaimViews
    And the call uses at most 1 SOQL query, 0 DML statements, and 300 ms of CPU

  @card:PRV-004 @api @op:ProviderSlots.decideExpenseClaims
  Scenario: Approve or reject claims
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And an Expense Claim "EC-1" for "Ava Reed" with Status "Submitted"
    And an Expense Claim "EC-2" for "Ben Ortiz" with Status "Submitted"
    When "Casey Coordinator" calls ProviderSlots.decideExpenseClaims with:
      """json
      { "claimIds": ["{Expense Claim EC-1}", "{Expense Claim EC-2}"], "outcome": "Approved" }
      """
    Then the call returns 2 RecordResults with success true
    And Expense Claims "EC-1" and "EC-2" have Status "Approved" and Approved By "Casey Coordinator"
    And a Message is logged for "Ava Reed" and for "Ben Ortiz" about their claim

  @card:PRV-004 @api @op:ProviderSlots.decideExpenseClaims @negative
  Scenario: Decide expense claims is refused for more than 200 claims
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    When "Casey Coordinator" calls ProviderSlots.decideExpenseClaims with 201 claimIds and outcome "Rejected"
    Then the call is refused with "PW_Error_Too_Many"

  @card:PRV-004 @api @op:ProviderSlots.decideExpenseClaims @negative
  Scenario: Approving a claim over the yearly limit needs a note
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And the Portwood Settings Yearly Stipend Limit is 600.00
    And "Ava Reed" has been paid 590.00 this year and has a Submitted Expense Claim "EC-1" for 20.00
    When "Casey Coordinator" calls ProviderSlots.decideExpenseClaims for "EC-1" with outcome "Approved" and no note
    Then the call returns 1 RecordResult with success false and errorKey "PW_Error_Prv_Needs_Note"
    And Expense Claim "EC-1" keeps Status "Submitted"
    And when "Casey Coordinator" calls it again with the note "Board approved", "EC-1" has Status "Approved" and Decision Note "Board approved"

  @card:PRV-004 @api @op:ProviderSlots.decideExpenseClaims @bulk
  Scenario: Decide 200 expense claims in one call
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And 200 Expense Claims with Status "Submitted"
    When "Casey Coordinator" calls ProviderSlots.decideExpenseClaims with all 200 claimIds and outcome "Approved"
    Then the call returns 200 RecordResults with success true
    And the call uses at most 3 SOQL queries, 2 DML statements, and 1000 ms of CPU

  @card:PRV-004 @api @op:ProviderSlots.buildPayoutBatch
  Scenario: Gather approved stipends and claims for a period into payouts, checking year-to-date thresholds
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And the Stipends slot uses the "Demo" adapter
    And "Ava Reed" has 2 approved Expense Claims last month for 12.00 and 18.00
    And "Ben Ortiz" has 1 approved Expense Claim last month for 30.00
    And "Cy Lane" has 1 approved Expense Claim this month for 9.00
    When "Adrian Admin" calls ProviderSlots.buildPayoutBatch with:
      """json
      { "range": { "startDate": "{first day of last month}", "endDate": "{last day of last month}" } }
      """
    Then the call returns a PayoutBatchView with payouts 2, total 60.00, and status "Draft"
    And the Payout Batch has a Payout of 30.00 for "Ava Reed" and a Payout of 30.00 for "Ben Ortiz"
    And the 3 claims from last month keep Status "Approved" and each points at its Payout
    And "Cy Lane"'s claim has no Payout
    And with the Portwood Settings Yearly Stipend Limit blank, overYearLimit is 0 and no Payout has Over Yearly Limit checked

  @card:PRV-004 @api @op:ProviderSlots.buildPayoutBatch @negative
  Scenario: Build payout batch is refused
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And these cases, each tried on its own:
      | state                                                                   | range                                    | labelKey                    |
      | the Stipends slot uses the "Demo" adapter                               | a range whose end is before its start    | PW_Error_Validation         |
      | the Stipends slot uses the "Flow" adapter with a Flow name that no longer exists | last month                      | PW_Error_Prv_Slot_Not_Ready |
    And the case's state
    When "Adrian Admin" calls ProviderSlots.buildPayoutBatch with the case's range
    Then the call is refused with the case's labelKey
    And no Payout Batch is saved

  @card:PRV-004 @api @op:ProviderSlots.exportPayoutCsv
  Scenario: A CSV of a payout batch for the org's accounts payable tool
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And a Payout Batch "PB-1" with a Payout of 30.00 for "Ava Reed" and a Payout of 30.00 for "Ben Ortiz"
    When "Adrian Admin" calls ProviderSlots.exportPayoutCsv with the Id of "PB-1"
    Then the call returns a FileLink whose fileName ends in ".csv"
    And the CSV has a header row and 2 payout rows whose amounts add up to 60.00
    And the CSV holds no bank account or tax ID numbers

  @card:PRV-004 @api @op:ProviderSlots.exportPayoutCsv @negative
  Scenario: Export payout CSV is refused for an Id that is not a batch
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    When "Adrian Admin" calls ProviderSlots.exportPayoutCsv with the Id of a deleted Payout Batch
    Then the call is refused with "PW_Error_Not_Found"

  @card:PRV-004 @api @op:ProviderSlots.recordPayoutResults @system
  Scenario: Store payout results from the org's payment tool
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And a Payout Batch "PB-1" with Status "Sent" and Payouts for "Ava Reed" and "Ben Ortiz" with known requestKeys
    When the system calls ProviderSlots.recordPayoutResults through the Record Payout action (PW_RecordPayoutAction) with a Paid result for each Payout
    Then the call returns 2 RecordResults with success true
    And both Payouts have Status "Paid" and a Provider Reference
    And Payout Batch "PB-1" has Status "Completed"
    And a Message is logged for "Ava Reed" and for "Ben Ortiz" about their payout

  @card:PRV-004 @api @op:ProviderSlots.recordPayoutResults @system
  Scenario: Record payout results refuses unknown and repeated results
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And these cases, each tried on its own:
      | state                                | key                | labelKey                     |
      | and Status "Sent"                    | not-a-real-request | PW_Error_Prv_Unknown_Request |
      | whose Paid result was already stored | {request key 1}    | PW_Error_Prv_Replayed_Result |
    And a Payout "PO-1" for "Ava Reed" with requestKey "{request key 1}" the case's state
    When the system calls ProviderSlots.recordPayoutResults with a Paid result for "PO-1" and requestKey the case's key
    Then the RecordResult has success false and errorKey the case's labelKey
    And Payout "PO-1" is unchanged

  @card:PRV-004 @api @op:ProviderSlots.recordPayoutResults @system @negative
  Scenario: Record payout results is refused for more than 200 results
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    When the system calls ProviderSlots.recordPayoutResults with 201 results
    Then the call is refused with "PW_Error_Too_Many"

  @card:PRV-004 @api @op:ProviderSlots.recordPayoutResults @system @bulk
  Scenario: Store 200 payout results in one call
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And a Payout Batch with 200 Payouts with Status "Sent" and known requestKeys
    When the system calls ProviderSlots.recordPayoutResults with a Paid result for each
    Then the call returns 200 RecordResults with success true
    And the call uses at most 3 SOQL queries, 5 DML statements, and 1500 ms of CPU

  # ---------------------------------------------------------------------------
  # PRV-005: Connect a background check or payment provider (Console screen "provider-slots")
  # ---------------------------------------------------------------------------

  @card:PRV-005 @api @ui @op:ProviderSlots.getSlotStatuses
  Scenario: An admin picks an adapter and the test request is answered
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And "Adrian Admin" is signed in to the Console
    When "Adrian Admin" opens the Console at "#/provider-slots", opens the Background Checks slot, picks the "Demo" adapter, clicks the blue button on the review step, and clicks Send a test request
    Then the slot shows as ready, in words and with an icon, with the time of the last test
    And a signed "Provider Request" event (PW_Provider_Request__e) with Slot "Background Check" and Action "Test" was published from the outbox
    And ProviderSlots.getSlotStatuses shows the Background Checks slot on the Demo adapter

  @card:PRV-005 @api @ui @op:ProviderSlots.getSlotStatuses
  Scenario: A slot with no adapter stays off
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And the Payments slot has no active adapter
    When "Adrian Admin" opens the Console at "#/provider-slots"
    Then the Payments slot shows as off, in words and with an icon, with a link to the Plug in a provider steps
    And ProviderSlots.getSlotStatuses returns the Payments slot with ready false and a reasonKey

  @card:PRV-005 @api @ui @op:ProviderSlots.configureSlot @op:ProviderSlots.getSlotStatuses @op:ProviderSlots.sendTestRequest
  Scenario: No slot makes an outside call from Portwood
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And every slot uses the "Demo" adapter
    When "Adrian Admin" opens the Console at "#/provider-slots" and sends a test request through each of the four slots
    Then each slot shows the test as answered
    And no Apex callout, Named Credential, or Remote Site Setting was used
    And the browser made no request to any host other than the org

  @card:PRV-005 @ui @op:ProviderSlots.configureSlot @op:ProviderSlots.sendTestRequest @negative
  Scenario: The provider slots screen shows refusals in plain words
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And "Adrian Admin" is signed in to the Console
    And these cases, each tried on its own:
      | operation       | labelKey                    | action                              | message                                                              |
      | configureSlot   | PW_Error_Validation         | finishes the Plug in a provider wizard | Something needs a fix. Check the answers marked in red.           |
      | configureSlot   | PW_Error_Prv_Bad_Adapter    | finishes the Plug in a provider wizard | Portwood can't find that Flow or Apex class. Check the name.      |
      | sendTestRequest | PW_Error_Prv_Slot_Not_Ready | sends a test request                | This provider isn't set up yet. Finish the Plug in a provider steps. |
    And ProviderSlots.the case's operation is set to fail with the case's labelKey
    When "Adrian Admin" the case's action on "#/provider-slots"
    Then the step shows the case's message

  @card:PRV-005 @ui @op:ProviderSlots.configureSlot @op:ProviderSlots.getSlotStatuses @op:ProviderSlots.sendTestRequest @bulk @a11y
  Scenario: The provider slots list stays usable with 200 rows
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And getSlotStatuses returns 200 SlotStatuses
    When "Adrian Admin" opens the Console at "#/provider-slots"
    Then the list is paged, sorted, and every row is reachable by keyboard

  @card:PRV-005 @ui @op:ProviderSlots.configureSlot @op:ProviderSlots.getSlotStatuses @op:ProviderSlots.sendTestRequest @a11y
  Scenario: The provider slots screen works by keyboard only
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    When "Adrian Admin" opens the Console at "#/provider-slots" and uses only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # PRV-006: Run background checks (Console screen "background-checks")
  # ---------------------------------------------------------------------------

  @card:PRV-006 @api @ui @op:ProviderSlots.listBackgroundChecks @op:ProviderSlots.requestBackgroundChecks @op:ProviderSlots.reviewBackgroundCheck
  Scenario: A safety officer requests checks for two people with consent
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And the Background Checks slot uses the "Demo" adapter
    And volunteers "Ben Ortiz" and "Cy Lane" each with a signed background check Authorization Form
    And "Sam Safety" is signed in to the Console
    When "Sam Safety" opens the Console at "#/background-checks", starts Request checks, picks "Ben Ortiz" and "Cy Lane", picks the package "Standard County", and clicks the blue button on the review step
    Then the list shows both people with status "Requested"
    And 2 Outgoing Provider Requests with Slot "Background Check" were saved and sent
    And after the Demo adapter answers, the list shows both people with a result

  @card:PRV-006 @api @ui @op:ProviderSlots.listBackgroundChecks @op:ProviderSlots.requestBackgroundChecks @op:ProviderSlots.reviewBackgroundCheck @negative
  Scenario: A person without consent is refused
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And the Background Checks slot uses the "Demo" adapter
    And "Ava Reed" has not signed a background check Authorization Form
    And "Sam Safety" is signed in to the Console
    When "Sam Safety" requests a check for "Ava Reed" on "#/background-checks"
    Then the screen says "Ava Reed" must sign the consent form first and that the form was sent
    And "Ava Reed" has a Background Check with Status "Consent Needed"
    And no Provider Request event was published for "Ava Reed"

  @card:PRV-006 @api @ui @op:ProviderSlots.listBackgroundChecks @op:ProviderSlots.requestBackgroundChecks @op:ProviderSlots.reviewBackgroundCheck
  Scenario: A result to review is cleared or not cleared
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And "Ben Ortiz" has a Background Check "BC-1" with Status "Needs Review"
    And "Cy Lane" has a Background Check "BC-2" with Status "Needs Review"
    And "Sam Safety" is signed in to the Console
    When "Sam Safety" opens "#/background-checks", clears "BC-1", and marks "BC-2" not cleared with the note "Starting the notice steps"
    Then "BC-1" shows "Clear" and "BC-2" shows that the pre-adverse notice was sent with the date the waiting period ends
    And Background Check "BC-1" has Status "Clear" and Reviewed By "Sam Safety"
    And Background Check "BC-2" has Decision Note "Starting the notice steps"

  @card:PRV-006 @ui @op:ProviderSlots.requestBackgroundChecks @op:ProviderSlots.reviewBackgroundCheck @negative
  Scenario: The background checks screen shows refusals in plain words
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And "Sam Safety" is signed in to the Console
    And these cases, each tried on its own:
      | operation               | labelKey                    | action                     | message                                                              |
      | requestBackgroundChecks | PW_Error_Too_Many           | requests checks            | That is too many at once. Pick 200 or fewer and try again.           |
      | requestBackgroundChecks | PW_Error_Prv_Slot_Not_Ready | requests checks            | This provider isn't set up yet. Finish the Plug in a provider steps. |
      | reviewBackgroundCheck   | PW_Error_Not_Found          | reviews a check            | We couldn't find that. It may have been removed.                     |
      | reviewBackgroundCheck   | PW_Error_Prv_Waiting_Period | takes adverse action       | The waiting period isn't over yet.                                   |
    And ProviderSlots.the case's operation is set to fail with the case's labelKey
    When "Sam Safety" the case's action on "#/background-checks"
    Then the step shows the case's message

  @card:PRV-006 @ui @op:ProviderSlots.listBackgroundChecks @op:ProviderSlots.requestBackgroundChecks @op:ProviderSlots.reviewBackgroundCheck @bulk @a11y
  Scenario: The background checks list stays usable with 200 rows
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And listBackgroundChecks returns 200 BackgroundCheckViews
    When "Sam Safety" opens the Console at "#/background-checks"
    Then the list is paged with checks needing review first, and every row is reachable by keyboard

  @card:PRV-006 @ui @op:ProviderSlots.listBackgroundChecks @op:ProviderSlots.requestBackgroundChecks @op:ProviderSlots.reviewBackgroundCheck @a11y
  Scenario: The background checks screen works by keyboard only
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    When "Sam Safety" opens the Console at "#/background-checks" and uses only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # PRV-007: Pay stipends and expenses (Console screen "stipends")
  # ---------------------------------------------------------------------------

  @card:PRV-007 @api @ui @op:ProviderSlots.buildPayoutBatch @op:ProviderSlots.decideExpenseClaims @op:ProviderSlots.exportPayoutCsv @op:ProviderSlots.listExpenseClaims
  Scenario: An admin approves claims and builds a batch
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And the Stipends slot uses the "Demo" adapter
    And "Ava Reed" and "Ben Ortiz" each have a Submitted Expense Claim last month for 20.00
    And "Adrian Admin" is signed in to the Console
    When "Adrian Admin" opens the Console at "#/stipends", selects both claims, clicks Approve, then builds a payout batch for last month and clicks the blue button on the review step
    Then the screen shows a batch with 2 payouts totaling 40.00
    And both Expense Claims have Status "Approved" and point at a Payout in the new Payout Batch

  @card:PRV-007 @ui @op:ProviderSlots.buildPayoutBatch @op:ProviderSlots.decideExpenseClaims @op:ProviderSlots.exportPayoutCsv @op:ProviderSlots.listExpenseClaims
  Scenario: A claim over the limit needs a note
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And the Portwood Settings Yearly Stipend Limit is 600.00
    And "Ava Reed" has been paid 590.00 this year and has a Submitted Expense Claim for 20.00
    And "Adrian Admin" is signed in to the Console
    When "Adrian Admin" tries to approve "Ava Reed"'s claim on "#/stipends" without a note
    Then the step shows "This puts them over the yearly stipend limit. Add a note to approve it."
    And the claim keeps Status "Submitted" until a note is given
    And after "Adrian Admin" adds the note "Board approved" and approves, the claim has Status "Approved" and Decision Note (PW_Decision_Note__c) "Board approved"

  @card:PRV-007 @api @ui @op:ProviderSlots.buildPayoutBatch @op:ProviderSlots.decideExpenseClaims @op:ProviderSlots.exportPayoutCsv @op:ProviderSlots.listExpenseClaims
  Scenario: The CSV totals match the batch
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And a Payout Batch "PB-1" with 3 Payouts totaling 75.50
    And "Adrian Admin" is signed in to the Console
    When "Adrian Admin" opens "PB-1" on "#/stipends" and downloads the CSV
    Then the downloaded CSV has 3 payout rows whose amounts add up to 75.50
    And the batch on the screen shows the total 75.50

  @card:PRV-007 @ui @op:ProviderSlots.buildPayoutBatch @op:ProviderSlots.decideExpenseClaims @op:ProviderSlots.exportPayoutCsv @negative
  Scenario: The stipends screen shows refusals in plain words
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And "Adrian Admin" is signed in to the Console
    And these cases, each tried on its own:
      | operation           | labelKey                    | action               | message                                                              |
      | decideExpenseClaims | PW_Error_Too_Many           | approves claims      | That is too many at once. Pick 200 or fewer and try again.           |
      | buildPayoutBatch    | PW_Error_Validation         | builds a batch       | Something needs a fix. Check the answers marked in red.              |
      | buildPayoutBatch    | PW_Error_Prv_Slot_Not_Ready | builds a batch       | This provider isn't set up yet. Finish the Plug in a provider steps. |
      | exportPayoutCsv     | PW_Error_Not_Found          | downloads the CSV    | We couldn't find that. It may have been removed.                     |
    And ProviderSlots.the case's operation is set to fail with the case's labelKey
    When "Adrian Admin" the case's action on "#/stipends"
    Then the step shows the case's message

  @card:PRV-007 @ui @op:ProviderSlots.buildPayoutBatch @op:ProviderSlots.decideExpenseClaims @op:ProviderSlots.exportPayoutCsv @op:ProviderSlots.listExpenseClaims @bulk @a11y
  Scenario: The expense claims list stays usable with 200 claims
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And listExpenseClaims returns 200 ExpenseClaimViews
    When "Adrian Admin" opens the Console at "#/stipends"
    Then the list is paged, sortable, and every row is reachable by keyboard

  @card:PRV-007 @ui @op:ProviderSlots.buildPayoutBatch @op:ProviderSlots.decideExpenseClaims @op:ProviderSlots.exportPayoutCsv @op:ProviderSlots.listExpenseClaims @a11y
  Scenario: The stipends screen works by keyboard only
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    When "Adrian Admin" opens the Console at "#/stipends" and uses only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # PRV-008: Give or claim expenses (portal page "give-and-claims")
  # ---------------------------------------------------------------------------

  @card:PRV-008 @api @ui @op:ProviderSlots.getGiveLink @op:ProviderSlots.submitMyExpenseClaim @public
  Scenario: A volunteer opens the Give link
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And the Donations slot uses the "Demo" adapter with the donation link "https://give.example.org/riverside"
    And nobody is signed in to the portal
    When the visitor opens the portal at "#/give-and-claims" and clicks Give
    Then the portal called getGiveLink with no session field
    And the Give button opens "https://give.example.org/riverside" in a new tab

  @card:PRV-008 @api @ui @op:ProviderSlots.getGiveLink @op:ProviderSlots.submitMyExpenseClaim @guest
  Scenario: A volunteer claims mileage with a receipt
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And Portwood Settings Stipends On is checked
    And "Ava Reed" is signed in to the portal by magic link
    When "Ava Reed" opens the portal at "#/give-and-claims", starts a mileage claim for 24 miles yesterday, adds the receipt photo "odometer.jpg", and clicks the blue button
    Then the page thanks "Ava Reed" and shows the claim as submitted
    And one Expense Claim is saved for "Ava Reed" with Category "Mileage", Miles 24, Status "Submitted", and a Receipt File ID

  @card:PRV-008 @api @ui @op:ProviderSlots.getGiveLink @op:ProviderSlots.submitMyExpenseClaim @guest @negative
  Scenario: A claim without a receipt is refused
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And Portwood Settings Stipends On is checked
    And "Ava Reed" is signed in to the portal by magic link
    When "Ava Reed" fills in an expense claim for 30.00 on "#/give-and-claims" with no receipt and clicks the blue button
    Then the step shows "Something needs a fix. Check the answers marked in red." next to the receipt
    And no Expense Claim is saved

  @card:PRV-008 @ui @op:ProviderSlots.getGiveLink @op:ProviderSlots.submitMyExpenseClaim @public
  Scenario: The Give button is hidden when the donation slot is off
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And the Donations slot has no active adapter
    When the visitor opens the portal at "#/give-and-claims"
    Then no Give button is shown

  @card:PRV-008 @ui @op:ProviderSlots.getGiveLink @op:ProviderSlots.submitMyExpenseClaim @guest
  Scenario: The claim form sends a signed-out person to Sign in
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And nobody is signed in to the portal
    When the visitor opens the claim form on "#/give-and-claims"
    Then the page shows Sign in for the claim form
    And no signed-in operation was called

  @card:PRV-008 @ui @op:ProviderSlots.getGiveLink @op:ProviderSlots.submitMyExpenseClaim @guest @security
  Scenario: A 401 answer on the claims page clears the session
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And "Ava Reed" is signed in to the portal by magic link
    And her Portal Session is revoked
    When "Ava Reed" submits a mileage claim on "#/give-and-claims"
    Then the stored session is cleared and the page shows Sign in
    And the session key appeared only in POST bodies, never in a URL or a log line

  @card:PRV-008 @ui @op:ProviderSlots.submitMyExpenseClaim @guest @negative @security
  Scenario: The claims page shows refusals in plain words
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And "Ava Reed" is signed in to the portal by magic link
    And these cases, each tried on its own:
      | labelKey                | message                                                                           |
      | PW_Error_Not_Authorized | You can't do that. Sign in again, or ask a coordinator for access.                |
      | PW_Error_Validation     | Something needs a fix. Check the answers marked in red.                           |
      | PW_Error_Feature_Off    | This part of Portwood is turned off. An admin can turn it on in Portwood Settings. |
    And ProviderSlots.submitMyExpenseClaim is set to fail with the case's labelKey
    When "Ava Reed" submits a claim on "#/give-and-claims"
    Then the step shows the case's message

  @card:PRV-008 @ui @op:ProviderSlots.getGiveLink @op:ProviderSlots.submitMyExpenseClaim @guest @a11y
  Scenario: The give and claims page works on a small screen and by keyboard
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And "Ava Reed" is signed in to the portal by magic link
    When "Ava Reed" opens "#/give-and-claims" at 320 px wide with the browser zoomed to 200% and uses only the keyboard
    Then every control is reachable with visible focus and nothing is cut off
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # PRV-009: Review a background check result (LWC pwBackgroundCheckReview)
  # ---------------------------------------------------------------------------

  @card:PRV-009 @api @ui @op:ProviderSlots.reviewBackgroundCheck
  Scenario: A reviewer clears a result
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And "Ben Ortiz" has a Background Check "BC-1" with Status "Needs Review"
    And "Sam Safety" is signed in to Salesforce
    When "Sam Safety" opens Background Check "BC-1" from the Background Checks list view, picks Clear in the review card, and clicks the blue button
    Then the card shows "Clear" with today's date
    And Background Check "BC-1" has Status "Clear" and Reviewed By "Sam Safety"

  @card:PRV-009 @api @ui @op:ProviderSlots.reviewBackgroundCheck @negative
  Scenario: Not cleared needs a reason
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And "Ben Ortiz" has a Background Check "BC-1" with Status "Needs Review"
    And "Sam Safety" is signed in to Salesforce
    When "Sam Safety" opens Background Check "BC-1", picks Not cleared, leaves the reason blank, and clicks the blue button
    Then the card asks for a reason in plain words next to the reason box
    And Background Check "BC-1" still has Status "Needs Review"

  @card:PRV-009 @ui @op:ProviderSlots.reviewBackgroundCheck
  Scenario: Only the safety officer can review
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And "Ben Ortiz" has a Background Check "BC-1" with Status "Needs Review"
    And "Casey Coordinator" is signed in to Salesforce
    When "Casey Coordinator" opens a page that holds the review card for "BC-1"
    Then the card shows no Clear or Not cleared choices
    And Background Check "BC-1" still has Status "Needs Review"

  @card:PRV-009 @ui @op:ProviderSlots.reviewBackgroundCheck @negative
  Scenario: The review card shows refusals in plain words
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    And these cases, each tried on its own:
      | labelKey                    | message                                          |
      | PW_Error_Not_Found          | We couldn't find that. It may have been removed. |
      | PW_Error_Prv_Waiting_Period | The waiting period isn't over yet.               |
    And ProviderSlots.reviewBackgroundCheck is set to fail with the case's labelKey
    When "Sam Safety" saves a review on Background Check "BC-1"
    Then the card shows the case's message

  @card:PRV-009 @ui @op:ProviderSlots.reviewBackgroundCheck @a11y
  Scenario: The review card links to the Console and passes accessibility checks
    Given the default Portwood Settings
    And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And no request in this feature makes an HTTP callout
    When "Sam Safety" opens Background Check "BC-1"
    Then the "Open in Console" link points at "#/background-checks" for Background Check "BC-1"
    And the card is usable by keyboard only and the sa11y check finds no violations

  # ---------------------------------------------------------------------------------------------
  # A14: provider requests and results go through the System classes
  # ---------------------------------------------------------------------------------------------

  @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @negative @security
  Scenario: A background check result needs the provider intake permission and an allowed status change
    Given "Ben Ortiz" has a Background Check "BC-1" with Status "Clear" and requestKey "{request key 1}"
    And a Flow runs the Record Background Check Result action as a user without the custom permission PW_Provider_Intake
    When it sends a result for "{request key 1}" with status "Clear"
    Then the result fails with "PW_Error_Not_Authorized" before any query
    When the same result is sent by a user who holds PW_Provider_Intake, with status "Requested"
    Then that result fails with "PW_Error_Prv_Bad_Status_Change"
    And Background Check "BC-1" still has Status "Clear"

  @card:PRV-003 @api @op:ProviderSlots.requestCheckout @system @security
  Scenario: A guest checkout publishes only its own booking
    Given the payments slot is set up
    And a Published Event "Spring Fun Run" with Ticket Type "Supporter" at price 25.00
    And no session
    When anyone books one "Supporter" ticket with email "noa.park@example.org"
    Then one Payment is saved, from PW_ProviderSlotsPaymentsSystem, for Noa's Registration, with a Request ID and Request Sent On blank
    And the guest's transaction publishes no PW_Provider_Request__e, and the site guest user has no Create access on it
    And the Payment names only that Registration and its amount, and no other Contact or Registration

  @card:PRV-003 @api @op:ProviderSlots.recordPaymentResults @negative @security
  Scenario: A payment result needs the provider intake permission and an open request
    Given Noa's Registration has Payment Status "Pending" and an open checkout request "{request key 2}"
    When a user without PW_Provider_Intake records a Paid result for "{request key 2}"
    Then the result fails with "PW_Error_Not_Authorized"
    When a user who holds PW_Provider_Intake records a Paid result for a Correlation ID Portwood never sent
    Then the result fails with "PW_Error_Prv_Unknown_Request"
    And Noa's Registration still has Payment Status "Pending"

  @card:PRV-004 @api @op:ProviderSlots.submitMyExpenseClaim @guest
  Scenario: Mileage uses the rule of the assignment's program
    Given Portwood Settings Stipends On is checked
    And active Per Mile Stipend Rules "Food Bank mileage" at 0.50 for Program "Food Bank" and "Default mileage" at 0.67, the newest
    And "Ava Reed" has an Assignment "A-7" on a "Food Bank" Shift that ended yesterday
    And "Ava Reed" has a portal session
    When Ava claims 10 miles for Assignment "A-7" with description "Drove to the warehouse"
    Then the Expense Claim has Amount 5.00 and names Assignment "A-7"
    And a claim of 10 miles with no assignment has Amount 6.70
    And the answer's contactName is blank

  @card:PRV-004 @api @op:ProviderSlots.recordPayoutResults @negative @security
  Scenario: A payout result needs the provider intake permission
    Given a Payout "PO-1" with Status "Sent" and request key "{request key 3}"
    When a user without PW_Provider_Intake records a Paid result for "{request key 3}"
    Then the result fails with "PW_Error_Not_Authorized"
    And Payout "PO-1" still has Status "Sent"

  @card:PRV-011 @api @op:ProviderSlots.recordGifts @negative @security
  Scenario: A gift needs the provider intake permission
    Given neither NPSP nor Nonprofit Cloud is installed, and the donation slot is set up
    When a user without PW_Provider_Intake records a gift of 20.00 for "Ava Reed"
    Then the result fails with "PW_Error_Not_Authorized" and no Gift is saved
    And the same gift from a user who holds PW_Provider_Intake is saved

  @card:PRV-012 @api @op:ProviderSlots.buildPayoutBatch
  Scenario: Hourly and per-shift stipends join the payout batch
    Given Portwood Settings Stipends On is checked
    And Stipend Rules "Tutor hourly" Per Hour 15 for Role "Tutor" and "Event day flat" Per Shift 50 for Program "Events"
    And "Ava Reed" has 3 approved hours as a "Tutor" and one attended "Events" shift in the period, and one no-show
    When a coordinator builds the payout batch for the period
    Then Ava's Payout is 95.00 (3 hours at 15 and one shift at 50), and the no-show pays nothing
    And the call stays within 6 SOQL queries and 4 DML statements

  # ---------------------------------------------------------------------------
  # A32 red team follow-ups (docs/security/m0-red-team.md RT-19 to RT-29)
  # ---------------------------------------------------------------------------

  @card:PRV-014 @api @op:ProviderSlots.sendTestRequest @negative @security
  Scenario: Only admins send a test request, and it goes out through the outbox
    Given the Background Checks slot uses the "Demo" adapter
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a staff user "Erin Events" with the "Portwood Event Staff" permission set group
    When "Erin Events" calls ProviderSlots.sendTestRequest with slot "Background Check"
    Then the call is refused with "PW_Error_Not_Authorized"
    And no Outgoing Provider Request is saved
    When "Adrian Admin" calls ProviderSlots.sendTestRequest with slot "Background Check"
    Then one Outgoing Provider Request (PW_Provider_Outbox__c) is saved with Slot "Background Check", Adapter Name "Demo", and Action "Test"
    And the call itself publishes no PW_Provider_Request__e

  @card:PRV-014 @api @op:ProviderSlots.requestCheckout @system @security
  Scenario: A checkout request is saved, never published, and priced from the registration
    Given the Payments slot uses the "Demo" adapter
    And "Ava Reed" has a Registration "R-1" with Amount Due 40.00 and Payment Status "Pending"
    And "Ava Reed" has a Registration "R-2" with Payment Status "Pending" and an open Pending Payment
    And "Ava Reed" has a Registration "R-3" with Payment Status "Paid"
    When the system calls ProviderSlots.requestCheckout with "R-1", "R-2", and "R-3"
    Then one Payment is saved, for "R-1", with Amount 40.00, and one Outgoing Provider Request with Action "Checkout" for it
    And "R-2" and "R-3" get no new Payment and no request
    And the call publishes no PW_Provider_Request__e

  @card:PRV-014 @api @op:ProviderSlots.recordPaymentResults @system @negative @security
  Scenario: A payment result must match the amount due
    Given "Ava Reed" has a Payment "P-1" with Amount 40.00, Status "Pending", and request key "{request key 4}"
    And a user who holds PW_Provider_Intake runs the Record Payment action
    And these cases, each tried on its own:
      | result                                                    |
      | Paid with amount 0.01                                     |
      | Paid with amount -5.00                                    |
      | Paid with amount 400.00                                   |
    When the action records the case's result for "{request key 4}"
    Then that result fails with "PW_Error_Prv_Wrong_Amount"
    And "P-1" keeps Amount 40.00 and Status "Pending", and the Registration is not confirmed
    When the action records Paid with amount 40.00, then Refunded with amount 30.00, then Refunded with amount 20.00
    Then "P-1" has Amount Received 40.00 and Refunded Amount 30.00, Amount stays 40.00, and the last result fails with "PW_Error_Prv_Wrong_Amount"

  @card:PRV-015 @api @op:ProviderSlots.reviewBackgroundCheck @negative @security
  Scenario: Only Portwood code changes a check's status, person, consent, or dates
    Given a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And "Ben Ortiz" has a Background Check "BC-2" with Status "Requested"
    When "Sam Safety" saves Status "Clear" on "BC-2" straight to the record
    Then the save is refused with "PW_Error_Prv_Portwood_Only"
    When "Sam Safety" saves "BC-2" straight to the record with Person "Ava Reed"
    Then the save is refused with "PW_Error_Prv_Portwood_Only"
    When "Sam Safety" creates a Background Check for "Ava Reed" straight to the record with Status "Clear"
    Then the save is refused with "PW_Error_Prv_Portwood_Only"
    And "Sam Safety" cannot edit Authorized On, Authorization Form, Check Package, Requested On, Completed On, or Expires On on any check
    And "BC-2" still has Status "Requested", and "Ava Reed" has no Background Check

  @card:PRV-015 @api @op:ProviderSlots.requestBackgroundChecks @security
  Scenario: Consent counts only for its own check and package, for 30 days
    Given the Background Checks slot uses the "Demo" adapter
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And "Ben Ortiz" signed the Authorization Form for a "Standard County" check 31 days ago
    And "Cy Lane" signed the Authorization Form for a "Standard County" check 2 days ago
    When "Sam Safety" calls ProviderSlots.requestBackgroundChecks for "Ben Ortiz" and "Cy Lane" with package "Driving Record"
    Then both get a Background Check with Status "Consent Needed" and a Message with a link to the consent form
    And no Outgoing Provider Request is saved
    When "Cy Lane" signs the Authorization Form for that "Driving Record" check, and "Sam Safety" requests it again
    Then one Outgoing Provider Request with Action "Order" is saved, for "Cy Lane"'s "Driving Record" check

  @card:PRV-015 @api @op:ProviderSlots.reviewBackgroundCheck @negative
  Scenario: A second pre-adverse notice is refused and starts no new wait
    Given a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And "Ben Ortiz" has a Background Check "BC-3" with Status "Needs Review"
    And "Sam Safety" sent a Pre-Adverse Notice for "BC-3" 3 days ago
    When "Sam Safety" calls ProviderSlots.reviewBackgroundCheck for "BC-3" with outcome "Pre-Adverse Notice" and a note
    Then the call is refused with "PW_Error_Prv_Bad_Status_Change"
    And "BC-3" keeps its Pre-Adverse Notice Sent On from 3 days ago, and no new email is sent

  @card:PRV-016 @api @op:ProviderSlots.submitMyExpenseClaim @guest @negative @security
  Scenario: A portal login cannot approve or re-price its own claim
    Given Portwood Settings Stipends On is checked
    And "Ava Reed" is a portal login (large org mode) with a Submitted Expense Claim "EXP-1" for 12.00
    When "Ava Reed" updates "EXP-1" through the UI API with Status "Approved" and Amount 5000.00
    Then the update is refused, and "EXP-1" keeps Status "Submitted" and Amount 12.00
    When "Ava Reed" creates an Expense Claim through the UI API
    Then the create is refused for lack of access
    And a coordinator who saves Status "Approved" or a new Date on "EXP-1" straight to the record is refused with "PW_Error_Prv_Portwood_Only"

  @card:PRV-016 @api @op:ProviderSlots.submitMyExpenseClaim @guest @negative @security
  Scenario: Mileage is always priced by Portwood, and needs a rule in effect on its date
    Given Portwood Settings Stipends On is checked
    And a Stipend Rule "Driver mileage" with Paid By "Per Mile", Rate 0.50, and Effective From the first day of last month
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/provider-slots/submitMyExpenseClaim a Mileage claim for yesterday with miles 10 and amount 5000
    Then the claim is saved with Amount 5.00
    When "Ava Reed" posts a Mileage claim dated before the rule's Effective From
    Then the answer is HTTP 400 with "PW_Error_Prv_No_Mileage_Rule", and nothing is saved
    When "Ava Reed" posts a claim dated January 1 two years ago, or tomorrow, or with miles 501
    Then each answer is HTTP 400 with "PW_Error_Validation", and nothing is saved

  @card:PRV-016 @api @op:ProviderSlots.submitMyExpenseClaim @guest @negative @security
  Scenario: A receipt must really be an image or a PDF, and claims are rate limited
    Given Portwood Settings Stipends On is checked
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts a Supplies claim for 20.00 with a receipt "receipt.jpg" whose bytes are plain text
    Then the answer is HTTP 400 with "PW_Error_Validation", and no claim or file is saved
    When "Ava Reed" posts a Supplies claim for 20.00 with a real JPEG named "../../evil<script>.jpg"
    Then the claim is saved, and its file's title is "Receipt" and the claim number
    When "Ava Reed" posts 10 more claims today
    Then the 11th answer is HTTP 429 with "PW_Error_Rate_Limited", and nothing is saved for it

  @card:PRV-016 @api @op:ProviderSlots.submitMyExpenseClaim @guest @security
  Scenario: A receipt sent through the real portal site is saved on its claim
    Given Portwood Settings Stipends On is checked
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts a Supplies claim for 20.00 with a real JPEG receipt through the real portal site (the site's address and its API path)
    Then the answer is HTTP 200 with the claim, not HTTP 500
    And the claim's Receipt File ID is the ContentDocument linked to the claim, and its title is "Receipt" and the claim number

  @card:PRV-016 @api @op:ProviderSlots.decideExpenseClaims @negative
  Scenario: The yearly limit counts approved claims not yet paid
    Given Portwood Settings Yearly Stipend Limit is 500.00
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" has two Submitted Expense Claims this year, "EXP-2" and "EXP-3", for 400.00 each
    When "Casey Coordinator" calls ProviderSlots.decideExpenseClaims to approve "EXP-2" with no note
    Then "EXP-2" is Approved
    When "Casey Coordinator" calls ProviderSlots.decideExpenseClaims to approve "EXP-3" with no note
    Then that row fails with "PW_Error_Prv_Needs_Note", because "EXP-2" counts toward this year though it is not paid yet
    And an Approved claim dated last December counts toward last year's total, not this year's

  @card:PRV-016 @api @op:ProviderSlots.decideExpenseClaims
  Scenario: Rejecting a claim never needs a note
    Given Portwood Settings Yearly Stipend Limit is 500.00
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" was paid 600.00 this year and has a Submitted Expense Claim "EXP-4" for 20.00
    When "Casey Coordinator" calls ProviderSlots.decideExpenseClaims to reject "EXP-4" with no note
    Then "EXP-4" has Status "Rejected", and the row succeeds

  @card:PRV-017 @api @op:ProviderSlots.buildPayoutBatch @op:ProviderSlots.approvePayoutBatch @security
  Scenario: A payout batch is built once per period and nothing is sent until it is approved
    Given the Stipends slot uses the "Demo" adapter
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" has 2 approved Expense Claims last month for 12.00 and 18.00
    When "Casey Coordinator" calls ProviderSlots.buildPayoutBatch for last month
    Then the batch has Status "Draft", Covered Period of last month's first and last day, and a Payout of 30.00 for "Ava Reed"
    And no Outgoing Provider Request is saved, and no PW_Provider_Request__e is published
    When "Casey Coordinator" calls ProviderSlots.buildPayoutBatch for last month again, twice at the same moment
    Then each call is refused with "PW_Error_Prv_Period_Taken", and there is still one batch for last month
    And a staff user with the "Portwood Event Staff" permission set group who calls ProviderSlots.buildPayoutBatch is refused with "PW_Error_Not_Authorized"

  @card:PRV-017 @api @op:ProviderSlots.approvePayoutBatch
  Scenario: Approving a batch sends its payouts and holds the ones over the yearly limit
    Given the Stipends slot uses the "Demo" adapter
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Draft Payout Batch "PB-2" with a Pending Payout of 30.00 for "Ava Reed" and a Pending Payout of 900.00 for "Ben Ortiz" with Over Yearly Limit checked
    When "Casey Coordinator" calls ProviderSlots.approvePayoutBatch for "PB-2" with overLimit "Hold"
    Then "PB-2" has Status "Approved", Approved By "Casey Coordinator", and Approved On now
    And one Outgoing Provider Request with Action "Send" is saved, for "Ava Reed"'s Payout, and "Ben Ortiz"'s Payout stays Pending and unsent
    When "Casey Coordinator" calls ProviderSlots.approvePayoutBatch for "PB-2" again
    Then the call is refused with "PW_Error_Prv_Bad_Status_Change"
    And for a second Draft batch with an Over Yearly Limit payout, overLimit "Send" with no note is refused with "PW_Error_Prv_Needs_Note", and with a note sends every payout and keeps the note as Approval Note

  @card:PRV-017 @api @op:ProviderSlots.buildPayoutBatch @op:ProviderSlots.recordPayoutResults @security
  Scenario: Nothing is paid twice, and a failed payout is paid in the next batch
    Given the Stipends slot uses the "Demo" adapter
    And a Stipend Rule "Event day flat" Per Shift 50 for Program "Events"
    And "Ava Reed" attended one "Events" shift last month and "Ben Ortiz" attended one "Events" shift last month
    And last month's batch was built and approved, with a Payout for each, and each attended Assignment points at its Payout in Stipend Paid In
    When the payment tool records Paid for "Ava Reed"'s Payout and Failed for "Ben Ortiz"'s Payout
    Then last month's batch has Status "Completed", not "Failed"
    And "Ben Ortiz"'s Assignment no longer has a Stipend Paid In
    When "Casey Coordinator" builds this month's batch
    Then it pays "Ben Ortiz" 50.00 for last month's shift, and pays "Ava Reed" nothing for it

  @card:PRV-017 @api @negative @security
  Scenario: Staff cannot change or delete a payout or a batch
    Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    And a Completed Payout Batch "PB-3" with a Paid Payout of 30.00 for "Ava Reed"
    When "Casey Coordinator" or "Adrian Admin" edits the Payout's Amount, Person, or Status, or the batch's Status, straight to the record
    Then each save is refused for lack of access
    When either deletes the Payout or the batch
    Then each delete is refused for lack of access
    And neither can create a Payout or a Payout Batch by hand

  @card:PRV-017 @api @op:ProviderSlots.exportPayoutCsv @security
  Scenario: The payout CSV holds no request IDs
    Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an approved Payout Batch "PB-4" with Payouts for "Ava Reed" and "Ben Ortiz", each with a Request ID
    When "Casey Coordinator" calls ProviderSlots.exportPayoutCsv with the Id of "PB-4"
    Then the CSV has a header row and 2 payout rows
    And no Request ID or Correlation ID appears anywhere in the CSV

  @card:PRV-018 @api @ui @op:ProviderSlots.approvePayoutBatch
  Scenario: A coordinator approves a payout batch and it is sent
    Given the Stipends slot uses the "Demo" adapter
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Draft Payout Batch "PB-5" with Pending Payouts for "Ava Reed" and "Ben Ortiz"
    And "Casey Coordinator" is signed in to the Console
    When "Casey Coordinator" opens the Console at "#/stipends/batches", opens "PB-5", and clicks the blue Approve and send button, and confirms
    Then the batch shows as Approved, in words and with an icon
    And ProviderSlots.approvePayoutBatch was called once, and 2 Outgoing Provider Requests with Action "Send" are saved

  @card:PRV-018 @ui @op:ProviderSlots.approvePayoutBatch @negative
  Scenario: Payouts over the yearly limit stay held unless a note says why
    Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Draft Payout Batch "PB-6" with a Payout for "Ben Ortiz" that has Over Yearly Limit checked
    And "Casey Coordinator" is signed in to the Console
    When "Casey Coordinator" opens "PB-6" on the Stipends screen
    Then "Ben Ortiz"'s payout is marked over the yearly limit, in words and with an icon, and held
    When "Casey Coordinator" checks Send the held ones too and leaves the note blank, then clicks Approve and send
    Then the PW_Error_Prv_Needs_Note message shows in plain words next to the note, and nothing is sent

  @card:PRV-018 @ui @op:ProviderSlots.approvePayoutBatch @a11y
  Scenario: Approve batch works with the keyboard alone
    Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Draft Payout Batch "PB-7" with 200 Pending Payouts
    And "Casey Coordinator" is signed in to the Console
    When "Casey Coordinator" opens "PB-7" and approves it using only the keyboard
    Then every control is reachable with visible focus, the list of 200 payouts stays usable, and axe finds no WCAG 2.1 AA violations

  @card:PRV-019 @api @op:ProviderSlots.publishOutboxEvents @system @security
  Scenario: A Portwood event saved to the outbox is published by the Automated Process user
    Given Change Data Capture is on for Outgoing Provider Request (PW_Provider_Outbox__c)
    And no Portwood permission set, and not the site guest, has Create on "Application Submitted" (PW_Application_Submitted__e)
    When PW_OutboxEvents saves an Outgoing Provider Request with Kind "Application Submitted" for Application "APP-1"
    Then within a minute one "Application Submitted" event for "APP-1" is published, and its CreatedById is the Automated Process user
    And the row has Sent On set, and no Provider Request event (PW_Provider_Request__e) is published for it
    When the row changes again
    Then no second event is published

  @card:PRV-020 @api @op:ProviderSlots.recordCheckConsent @system @security
  Scenario: A signed background check form is recorded on its own check only
    Given "Cy Lane" has Background Checks "BC-5" (package "Driving Record") and "BC-6" (package "Basic"), both with Status "Consent Needed"
    And "Ben Ortiz" has a Background Check "BC-7" with Status "Consent Needed"
    And "Cy Lane" signed the Background Check Form, saved as Waiver Signature "WS-1"
    When the system calls ProviderSlots.recordCheckConsent for "BC-5" and for "BC-7", each with "Cy Lane" and "WS-1"
    Then "BC-5" has Authorization Form "WS-1" and Authorized On now, and its Status is still "Consent Needed"
    And the row for "BC-7" has errorKey "PW_Error_Not_Found", and "BC-7" is unchanged
    And "BC-6" has no Authorization Form

  @card:PRV-021 @api @op:ProviderSlots.listPayoutBatches
  Scenario: Staff find payout batches, newest first
    Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Payout Batches "PB-1" (Completed), "PB-2" (Approved), and "PB-3" (Draft), made in that order
    When Casey calls ProviderSlots.listPayoutBatches with no statuses
    Then the answer lists PB-3, PB-2, and PB-1, in that order, each with its payouts, total, and over-limit count
    And with statuses ["Draft"] the answer lists only PB-3

  @card:PRV-021 @api @op:ProviderSlots.getPayoutBatch
  Scenario: A batch's payouts come 200 at a time, and the held ones on request
    Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Draft Payout Batch "PB-7" with 250 Payouts, 3 of them with Over Yearly Limit checked
    When Casey calls ProviderSlots.getPayoutBatch for PB-7
    Then the answer has 200 payouts and a nextPayoutId, and canManage is true
    And the call with that nextPayoutId as afterPayoutId answers the other 50 and no nextPayoutId
    And the call with filter "Over Limit" answers the 3 held payouts

  @card:PRV-021 @api @op:ProviderSlots.getPayoutBatch @negative @security
  Scenario: Someone who cannot read payout batches is refused
    Given a staff user "Eve Events" with the "Portwood Event Staff" permission set group
    And a Draft Payout Batch "PB-7"
    When Eve calls ProviderSlots.listPayoutBatches and ProviderSlots.getPayoutBatch for PB-7
    Then both answer "PW_Error_Not_Authorized" and nothing about PB-7 comes back

# Acceptance scenarios for the portal shell (POR).
# Contracts: score/contracts/setup.yaml (getPortalBranding), score/contracts/portal-identity.yaml (whoAmI).
# Cards: score/tasks/por.yaml. Tags and step conventions: score/acceptance/README.md.

@module:por
Feature: Get around the volunteer portal
  The portal is the volunteer's front door. It shows the org's name, logo, and colors, keeps the
  sign-in from a magic link for the browser tab, and shows each page in the menu only to the
  people who may use it.

  # ---------------------------------------------------------------------------
  # POR-001: Portal shell (routes, menu, session, branding)
  # ---------------------------------------------------------------------------

  @card:POR-001 @api @ui @op:Setup.getPortalBranding @public
  Scenario: The portal shows the org name, logo, and colors
    Given the default Portwood Settings
    And Portwood Settings Organization Name is "Riverside Helpers" and Brand Color is "#1B5FAA"
    And a logo file "riverside-logo.png" is set as the portal logo
    And a volunteer "Ava Reed" with Volunteer Status "Active" and email "ava.reed@example.org"
    And nobody is signed in to the portal
    When the visitor opens the portal at "#/"
    Then the portal posts to portwood/v1/setup/getPortalBranding with no session field
    And the answer is HTTP 200 with a PortalBranding whose organizationName is "Riverside Helpers" and primaryColor is "#1B5FAA"
    And the page header shows the "riverside-logo.png" logo with the text "Riverside Helpers"
    And the page's primary buttons use the color "#1B5FAA"

  @card:POR-001 @ui @op:PortalIdentity.whoAmI @guest
  Scenario: A magic link key is kept for the tab and removed from the address bar
    Given the default Portwood Settings
    And Portwood Settings Organization Name is "Riverside Helpers" and Brand Color is "#1B5FAA"
    And a logo file "riverside-logo.png" is set as the portal logo
    And a volunteer "Ava Reed" with Volunteer Status "Active" and email "ava.reed@example.org"
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link" whose key is "{session key}"
    When "Ava Reed" opens the magic link from her email, which carries "{session key}" after the "#"
    Then the address bar shows "#/" with no session key in it
    And the session key is stored for this browser tab only
    And the portal posts to portwood/v1/portal-identity/whoAmI with the session key in the POST body
    And the header greets "Ava"

  @card:POR-001 @ui @op:PortalIdentity.whoAmI @op:Setup.getPortalBranding @public
  Scenario: A signed-out person sees only public pages
    Given the default Portwood Settings
    And Portwood Settings Organization Name is "Riverside Helpers" and Brand Color is "#1B5FAA"
    And a logo file "riverside-logo.png" is set as the portal logo
    And a volunteer "Ava Reed" with Volunteer Status "Active" and email "ava.reed@example.org"
    And nobody is signed in to the portal
    When the visitor opens the portal at "#/" and opens the menu
    Then the menu lists only pages that need no sign-in, such as opportunities, events, and Sign in
    And the menu has no My Schedule, My Hours, or lead tools entries
    And no signed-in operation was called

  @card:POR-001 @ui @op:PortalIdentity.whoAmI @op:Setup.getPortalBranding @guest
  Scenario: A signed-out person who opens a signed-in page is sent to Sign in
    Given the default Portwood Settings
    And Portwood Settings Organization Name is "Riverside Helpers" and Brand Color is "#1B5FAA"
    And a logo file "riverside-logo.png" is set as the portal logo
    And a volunteer "Ava Reed" with Volunteer Status "Active" and email "ava.reed@example.org"
    And nobody is signed in to the portal
    When the visitor opens the portal at "#/my-commitments"
    Then the page shows Sign in
    And no signed-in operation was called

  @card:POR-001 @api @ui @op:PortalIdentity.whoAmI @guest
  Scenario: A signed-in volunteer sees their name and the volunteer menu
    Given the default Portwood Settings
    And Portwood Settings Organization Name is "Riverside Helpers" and Brand Color is "#1B5FAA"
    And a logo file "riverside-logo.png" is set as the portal logo
    And a volunteer "Ava Reed" with Volunteer Status "Active" and email "ava.reed@example.org"
    And "Ava Reed" is signed in to the portal by magic link
    When "Ava Reed" opens the portal at "#/" and opens the menu
    Then the portal posts to portwood/v1/portal-identity/whoAmI and the answer is HTTP 200 with firstName "Ava" and lead false
    And the menu shows the signed-in pages and a Sign out button
    And the menu has no lead tools entries

  @card:POR-001 @api @ui @op:PortalIdentity.whoAmI @lead
  Scenario: A lead volunteer also sees the lead tools in the menu
    Given the default Portwood Settings
    And Portwood Settings Organization Name is "Riverside Helpers" and Brand Color is "#1B5FAA"
    And a logo file "riverside-logo.png" is set as the portal logo
    And a volunteer "Ava Reed" with Volunteer Status "Active" and email "ava.reed@example.org"
    And a volunteer "Leo Lead" with Lead Volunteer checked
    And a Shift "Saturday Sort" with Lead Volunteer "Leo Lead" that starts today
    And "Leo Lead" has a portal session with Sign-In Type "Lead"
    When "Leo Lead" opens the portal at "#/" and opens the menu
    Then the portal posts to portwood/v1/portal-identity/whoAmI and the answer is HTTP 200 with lead true
    And the menu shows the lead tools entries

  @card:POR-001 @ui @op:PortalIdentity.whoAmI @op:Setup.getPortalBranding @guest @negative @security
  Scenario: A 401 answer clears the stored session and shows Sign in
    Given the default Portwood Settings
    And Portwood Settings Organization Name is "Riverside Helpers" and Brand Color is "#1B5FAA"
    And a logo file "riverside-logo.png" is set as the portal logo
    And a volunteer "Ava Reed" with Volunteer Status "Active" and email "ava.reed@example.org"
    And "Ava Reed" is signed in to the portal by magic link
    And her Portal Session is revoked
    When "Ava Reed" opens the portal at "#/"
    Then the answer to whoAmI is HTTP 401 with label key "PW_Error_Not_Authorized"
    And the stored session is cleared and the page shows Sign in

  @card:POR-001 @ui @op:PortalIdentity.whoAmI @op:Setup.getPortalBranding @guest
  Scenario: The session key travels only in the POST body
    Given the default Portwood Settings
    And Portwood Settings Organization Name is "Riverside Helpers" and Brand Color is "#1B5FAA"
    And a logo file "riverside-logo.png" is set as the portal logo
    And a volunteer "Ava Reed" with Volunteer Status "Active" and email "ava.reed@example.org"
    And "Ava Reed" is signed in to the portal by magic link
    When "Ava Reed" opens the portal at "#/" and moves through every menu entry
    Then every signed-in call carries the session only in the POST body
    And no request URL, page address, or browser console line contains the session key
    And no public operation call carries a session field

  @card:POR-001 @api @op:PortalIdentity.whoAmI @guest @lead @negative @security
  Scenario: Who am I refuses a missing, expired, or forged session
    Given the default Portwood Settings
    And Portwood Settings Organization Name is "Riverside Helpers" and Brand Color is "#1B5FAA"
    And a logo file "riverside-logo.png" is set as the portal logo
    And a volunteer "Ava Reed" with Volunteer Status "Active" and email "ava.reed@example.org"
    And these cases, each tried on its own:
      | session                                                                   |
      | no session                                                                |
      | a blank session                                                           |
      | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
      | a portal session with Sign-In Type "Magic Link" that was revoked          |
      | a forged session key that matches no Portal Session                       |
      | a portal session with Sign-In Type "Kiosk" (no self or lead scope)        |
    And "Ava Reed" has the case's session
    When the portal posts to portwood/v1/portal-identity/whoAmI with that session
    Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
    And the answer carries no name or email

  @card:POR-001 @ui @op:PortalIdentity.whoAmI @guest @negative @security
  Scenario: The portal shell shows a refusal in plain words
    Given the default Portwood Settings
    And Portwood Settings Organization Name is "Riverside Helpers" and Brand Color is "#1B5FAA"
    And a logo file "riverside-logo.png" is set as the portal logo
    And a volunteer "Ava Reed" with Volunteer Status "Active" and email "ava.reed@example.org"
    And "Ava Reed" is signed in to the portal by magic link
    And PortalIdentity.whoAmI is set to fail with "PW_Error_Not_Authorized"
    When "Ava Reed" opens the portal at "#/"
    Then the page shows "You can't do that. Sign in again, or ask a coordinator for access."

  @card:POR-001 @ui @op:PortalIdentity.whoAmI @op:Setup.getPortalBranding @public @a11y
  Scenario: The portal shell works on a small screen and by keyboard
    Given the default Portwood Settings
    And Portwood Settings Organization Name is "Riverside Helpers" and Brand Color is "#1B5FAA"
    And a logo file "riverside-logo.png" is set as the portal logo
    And a volunteer "Ava Reed" with Volunteer Status "Active" and email "ava.reed@example.org"
    And nobody is signed in to the portal
    When the visitor opens "#/" at 320 px wide with the browser zoomed to 200% and uses only the keyboard to open the menu and follow each entry
    Then every control is reachable with visible focus and nothing is cut off
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # POR-002: Portal scaffold (site, Network, bundle, entry point, test harness)
  # ---------------------------------------------------------------------------

  @card:POR-002 @ui @public
  Scenario: The volunteer portal site is on and loads the portal app
    Given core and portal are deployed to a fresh scratch org
    And the admin has turned on the "PW Volunteer Portal" site as the article says
    When a visitor with no session opens the site's address
      """
      {{site}}/#/
      """
    Then the page loads the PW_Portal app and shows the org name from Portwood Settings
    And the page loads no script, style, font, or image from any host but the site's own
    And the browser console shows no error

  @card:POR-002 @api @public @security
  Scenario: The portal site answers an unknown guest operation with a plain 404
    Given core and portal are deployed to a fresh scratch org and the site is on
    When a visitor with no session posts an empty JSON body to the site's Apex REST path portwood/v1/setup/noSuchOperation
    Then the answer is HTTP 404 with labelKey "PW_Error_Not_Found" and no stack trace or class name
    And the answer has Cache-Control "no-store"

  @card:POR-002 @ui @public @a11y
  Scenario: The portal scaffold uses the Console's UI kit
    Given the portal app is built with npm run build in its bundle folder
    When the "portal is on" page renders at 320 px wide
    Then its buttons and headings are the Console kit's components, themed with the portal tokens
    And axe finds no WCAG 2.1 AA violations

  @card:POR-004 @ui
  Scenario: Every portal page has help that opens its article
    Given the volunteer portal with its routes
    When anyone opens a portal page that names an article and clicks Help
    Then that article opens from the portal's help index, at the step the page names
    And the help index lists only articles for volunteers

  @card:POR-004 @ui @a11y
  Scenario: Portal pages pass the layout check at desktop and phone widths
    Given the volunteer portal with its routes
    When npm run check:layout runs for the portal
    Then no portal route scrolls sideways at 1400px or 390px wide
    And axe finds no WCAG 2.1 AA violations on any route

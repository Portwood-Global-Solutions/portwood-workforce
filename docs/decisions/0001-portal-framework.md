# 0001: Portal framework

- **Status**: Accepted (Gate 0 spike, Movement 0)
- **Date**: 2026-12-13
- **Scope**: the Portwood Workforce Portal package (`force-app/portal`)

## Question

Can a Salesforce Multi-Framework React UI bundle (`UIBundle`, target `Experience`), shipped from an unlocked package directory, serve both of these on one Experience Cloud site?

1. **Small org mode**: guest users, in an Enterprise org with no Experience Cloud member licenses, calling guest-safe Apex.
2. **Large org mode**: logged-in portal users.

If it could not, standing rule 6 says the portal falls back to LWC on a guest LWR site, with no change to Apex.

## Decision

**Build the portal in React** (`PW_Portal`, target `Experience`) on the site `PW_Volunteer_Portal` (URL prefix `volunteer`), for both identity modes. Gate 0 passes. The LWC fallback is not needed, except for orgs that cannot run Multi-Framework at all (see Limits).

The portal build must follow these rules. The spike found each one the hard way:

1. **Guest calls use plain same-origin `fetch` to Apex REST** through the site's API proxy: `${SFDC_ENV.apiPath}/services/apexrest/...`. Do not use the Data SDK's `sdk.fetch` for guest calls. It always asks `/ui-api/session/csrf` for a token first, and that endpoint answers guests with `401 INSUFFICIENT_ACCESS`. Turning on "API Enabled" for the guest did not change that.
2. **Guest endpoints are `global` `@RestResource` classes** (`PW_Guest*Resource`, `without sharing`, header comment). CLAUDE.md now says so, and the contracts track generates them for every guest, lead, and kiosk operation. Aura endpoints on the React site path return the app's HTML, not data.
3. **Logged-in calls send `X-CSRF-Token`.** For a logged-in user, the CSRF endpoint answers 200, and an Apex REST POST without the header is refused with 401. The generated client fetches the token once and sends it when it has one, as `src/api/spikeClient.ts` does.
4. **Site membership comes from a packaged permission set**, listed in the Network's `networkMemberGroups`, not from member profiles an admin adds by hand (see Upgrade risks). Since Gate 0 that set is `PW_Portal_Member`, assigned directly next to the `PW_Volunteer_Portal` permission set group (see "Gate 0: membership and permission set groups" below).
5. **The Network metadata must not carry `newSenderAddress`.** It is a pending sender change; once the org's sender differs, every later Network deploy fails with "operation is not allowed".
6. **Large org mode logins go through our own Apex REST login endpoint**, which calls `Site.login` and returns the frontdoor URL. React sites have no built-in login page and cannot be edited in Experience Builder. The only editor offered is "Agentforce Vibes", which admins never need to use. The spike's endpoint returns that URL to page script with no rate limit; the real endpoint must follow rule F1 under [Follow-up](#follow-up-security-rules-for-the-real-portal) instead (red team RT-06).

## Results

| Check | Result | Evidence |
| --- | --- | --- |
| Guest page loads and renders | **Yes.** First load is about 0.75 to 1.0 s, and data is ready at about 0.6 to 0.9 s. | `0001/guest-home.png`, `0001/guest-first-load.json` |
| Guest calls guest Apex and sees only published, allow-listed fields | **Yes.** An Apex REST GET returns 200 with only the DTO fields. The staff-only note and the unpublished row never appear. | `0001/guest-api-calls.txt`, `0001/guest-home.png` |
| Magic link (small org mode) resolves the Contact | **Yes.** The key is read from `#token=`, removed from the address bar, and resolved by its SHA-256 digest. | `0001/guest-magic-link.png` |
| Bad keys fail closed | **Yes.** Unknown, malformed, over-long, and blank keys all get 401 with the same body. | test `guest: unknown, malformed, and blank keys…` |
| Guest cannot read the object directly | **Yes, denied on all 10 paths tried**: REST sobjects and query through the proxy (404), UI API record (401), GraphQL through the proxy (401), REST on the site path and the vforcesite path (401), GraphQL on the site path (401), and Aura `getRecord` on both paths (no data). This held with the org's guest GraphQL setting on. | `0001/guest-api-denials.txt` |
| Large org mode: portal user signs in and the app sees their ContactId | **Yes.** The user signs in through the React form, `Site.login` returns the frontdoor URL, and `whoAmI` returns mode `large` with the user's ContactId. | `0001/large-org-signed-in.png`, `0001/large-org.txt` |
| CSRF enforced for logged-in users | **Yes.** A POST without `X-CSRF-Token` gets 401; with the token it gets 200. | `0001/large-org.txt` |
| Portal user cannot read the object through GraphQL | **Yes.** The object is not in the user's schema. | `0001/large-org.txt` |
| Link preview tags (title, image) per page | **Per page type: yes. Per record: no.** The tags are in the served HTML, so crawlers see them without JavaScript. Two records show the same tags, because the HTML is static. `og:image` is relative (see Limits). | `0001/link-preview-tags.json` |
| Framing from an outside origin | **No.** The response carries `frame-ancestors 'self'`. No supported control changes it (see below). | `0001/framing-blocked.png`, `0001/framing-blocked.txt` |
| CORS from an outside origin | **Blocked by default. With an org CORS allowlist entry, simple GETs work.** The allowed headers are only `X-SFDC-Request-Id`, so JSON POSTs fail preflight. | `0001/cors-blocked.txt`, `0001/cors-allowed.txt` |
| `force-app/portal` as an unlocked package directory that depends on core | **Yes, at the metadata level.** `sf project deploy validate` succeeded with all 39 components and 10 of 10 Apex tests. No package or version was built (see Limits). | command below |
| Bundle size | Our JS is 227 KB (71 KB over the wire) and CSS is 1.4 KB. The platform adds `app-monitor.js`: 190 KB, or 55 KB over the wire. | `0001/guest-first-load.json` |
| Apex tests | 10 of 10 pass. Coverage is 98.6% for `PW_GuestSpikeController` and 92.3% for `PW_GuestSpikeLoginController`. | command below |
| Code Analyzer (Recommended plus AppExchange, all severities) | **0 violations, 0 suppressions, no parsing errors.** ESLint was confirmed to lint both TypeScript trees. | command below |

### Framing: what was tried

Each of these left the response at `frame-ancestors 'self'`:

- **The CustomSite's `clickjackProtectionLevel`**: set to "Allow framing by any page" through metadata. No effect on the React site; restored.
- **`clickjackProtectionLevel` in the site's `content.json`**: rejected by the schema.
- **`headers` in `ui-bundle.json`**: accepted by the schema, but not applied at runtime. A rewrite in the same file did apply.
- **The React site's own Site record (`ClickjackProtectionLevel`)**: not updateable through the API.
- **Workspaces > Administration**: no framing setting. It has Settings, Preferences, Members, Login & Registration, and Emails only.
- **Experience Builder**: not available for React sites.

So a website can link to the portal or use a script embed, but it cannot put the portal in a frame.

## Gate 0: membership and permission set groups

The score reconciliation turned every persona into a permission set group, so the portal persona is now the group `PW_Volunteer_Portal` (its access is split across small `PW_Grants_*` sets plus `PW_Guest`). The integrator tried it in a fresh scratch org with `force-app/core` and `force-app/portal` deployed and the spike's site (`Network`, `CustomSite`, `DigitalExperienceBundle`, `UIBundle`):

| Try | Result |
| --- | --- |
| Network `networkMemberGroups` names the group `PW_Volunteer_Portal` | **Deploy refused**: "In field: permissionSet - no PermissionSet named PW_Volunteer_Portal found". A Network names permission sets and profiles only. |
| Network names a plain, empty set `PW_Portal_Member` | Deploys. One `NetworkMemberGroup` row points at the set. |
| A portal user (High Volume Customer Portal) gets the group `PW_Volunteer_Portal` with `PW_Portal_Member` inside it | **Not a member**: no `NetworkMember` row, after a wait and after removing and assigning the group again. |
| A second portal user gets `PW_Portal_Member` assigned directly | **Member**: a `NetworkMember` row appears at once. |

So:

- `PW_Portal_Member` (`score/model/permission-sets.yaml`, `networkMember: true`) is a plain permission set in the portal package that grants nothing. It stays out of every group, because a set inside a group does not make a site member and would mislead an admin. The model generator refuses a `networkMember` set that is a group, grants anything, ships outside the portal package, or sits in a group.
- The model generator writes the `networkMemberGroups` block of every Network in `force-app/portal/main/default/networks/` from the sets marked `networkMember` (`tools/generators/model/network.ts`); `generate:check` fails when the block drifts. The rest of the Network file belongs to the portal site's card. The block has no `profile` entry, because `admin` may not resolve in a subscriber org (Upgrade risks).
- A portal login gets two assignments: the `PW_Volunteer_Portal` group for access and the `PW_Portal_Member` set for membership (step 9; `PortalIdentity.createPortalUsers`, IDN-002).

## Guest permissions actually needed

- **`PW_Guest` permission set**: Apex class access to the guest classes. **Nothing else**: no object permissions, no field permissions, and no "API Enabled".
- **Guest profile**: unchanged from what the site creates. "API Enabled" stays **off**. Guest Apex REST through the site proxy works without it, and that matches Salesforce's current guest-hardening advice.
- Guest calls carry no session and no CSRF token. So every guest endpoint can be called from anywhere, and the real endpoints need `PW_RateLimiter`, as CLAUDE.md requires.

## Portal user (large org mode) permissions actually needed

- Apex class access to the portal classes.
- The **"Apex REST Services"** user permission (`ApexRestServices`). Without it, every call answers `403 APEX_REST_SERVICES_DISABLED`. "API Enabled" is **not** needed.
- Site membership. The spike ships it as a `networkMemberGroups` entry for the portal permission set, so assigning the permission set is enough. Users who held the permission set before the member group was added got access only after the set was removed and assigned again. Since Gate 0 the member set is `PW_Portal_Member`, and it must be assigned directly (see below).
- The license the spike used was **High Volume Customer Portal**. It is the same user type (`CspLitePortal`) as Customer Community, which the scratch org does not offer. Customer Community Plus and Partner Community were not tested.

## After install: what an admin clicks

**Before installing the Portal package**

1. Setup > Quick Find "Digital Experiences" > **Settings** > check **Enable Digital Experiences**, pick a domain name > **Save**. The spike did not install a package, so this order is inferred; confirm it in the first install rehearsal.

**Small org mode (every org)**

2. Install Portwood Workforce, then Portwood Workforce Portal.
3. Setup > Quick Find "Sites" > **Sites** > click **PW_Volunteer_Portal** > **Public Access Settings** > **View Users** > click **Site Guest User, PW_Volunteer_Portal** > **Permission Set Assignments** > **Edit Assignments** > move **Portwood Guest** to Enabled > **Save**. The spike walked this path up to the guest user in the scratch org.
4. Setup > Quick Find "All Sites" > **All Sites**: check that PW_Volunteer_Portal shows as active. In the spike it was live right after deploy, with no publish step. If it is not active: **Workspaces** > **Administration** > **Settings** > **Activate**.
5. **Workspaces** > **Administration** > **Emails**: set the sender name and address, then verify the address from the email Salesforce sends.
6. Leave **API Enabled** off on the guest profile.

**Large org mode (orgs with Experience Cloud logins)**

7. Make sure every account that will hold portal users has an owner **with a role**: Setup > Users > the owner > Edit > Role > Save. Salesforce refuses to create a portal user under an account whose owner has no role.
8. Pick the external profile:
   - Either Setup > Digital Experiences > **Settings** > check **Allow using standard external profiles for self-registration, user creation, and login** > Save,
   - or clone the Customer Community User profile and use the clone.
9. For each volunteer: open the Contact > **Enable Customer User** > choose the license and profile from step 8 > Save. Then on the new user: **Permission Set Group Assignments** > add **Portwood Volunteer (Portal)** (`PW_Volunteer_Portal`) > Save, and **Permission Set Assignments** > add **Portwood Portal Member** (`PW_Portal_Member`) > Save. The group gives access; only the directly assigned set makes the user a site member. Do **not** add members under Workspaces > Administration > Members; see Upgrade risks.

**Optional**

10. To show opportunities on the organization's own website with a script embed: Setup > Quick Find "CORS" > **CORS** > **New** > Origin URL = the website's origin (for example `https://www.example.org`) > **Save**. Framing the portal is not possible.

## What the setup assistant must create or check after install

Apex can do these, so the setup assistant should do them instead of the admin:

- **Assign `PW_Guest` to the site guest user** (a `PermissionSetAssignment` insert; step 3 above).
- **Check the site is active** and show step 4 if it is not.
- **Check portal account owners have a role**, and list the accounts that fail (step 7).
- **Assign the `PW_Volunteer_Portal` permission set group and the `PW_Portal_Member` permission set** when a volunteer gets a site login (step 9).

Apex cannot do these, so the assistant must guide the admin through the clicks:

- Enable Digital Experiences.
- Create or clone profiles.
- Add site members. Apex is refused with "DML operation Insert not allowed" on `NetworkMemberGroup`, which is why membership ships in the Network metadata.
- Verify the sender email.
- Add CORS origins.

## Limits and open items

- **Multi-Framework availability.** Salesforce announced React on Multi-Framework as generally available in July 2026 (Summer '26), for production orgs **on Hyperforce only**, and not in Government Cloud. An org without it is where the LWC on LWR fallback still applies. The setup assistant should check this first.
- **Packaging not yet proven.** The spike validated metadata only. The first beta package build and install rehearsal (build rules 14 and 15) must confirm three things:
  - that the `UIBundle`, `Network`, `CustomSite`, and `DigitalExperienceBundle` components package and install cleanly;
  - the order of steps 1 and 2;
  - what happens to the Network on upgrade.
- **Upgrade risks to test in the first upgrade rehearsal:**
  - Redeploying the Network replaced its member groups. Member profiles added through the API were removed, and the portal user then failed to log in with "No community access". If a package upgrade does the same, any member an admin adds by hand is lost on every upgrade. That is why membership ships as a packaged permission set (rule 4 above).
  - The Network's member group `profile` entry (`admin`) may not resolve in every subscriber org.
- **Per-record link previews** need server-rendered HTML. Static bundle HTML gives per-page-type tags only. Options to test later: a small Visualforce share page on the site that sets the tags and redirects to the React page, or one preview image for all records. `og:image` must be absolute for most crawlers, and the static bundle cannot know the org's domain. Write the domain in at runtime for in-page sharing, or use the share page above.
- **Platform telemetry.** The site injects `app-monitor.js`, which posts to the site's own Salesforce endpoint (`/sf/api/.../connect/proxy/ui-telemetry`). The call answers 401 for guests and 201 for logged-in users. It is same-origin Salesforce traffic, not an outside connection, but we cannot switch it off. It is recorded here against standing rule 2.
- **Bundle tooling files deploy with the bundle.** The repo's `.forceignore` excludes `src/**`, but `package.json`, `package-lock.json`, the `tsconfig` files, and `vite.config.ts` still deploy. The site does not serve them: `package.json` returns 404 and `vite.config.ts` returns the app's HTML. They still count toward the bundle's file limit and ship in the package.
- **SDK typings drift.** `ui-bundle.json` rewrites use `{ "route", "rewrite" }`. The SDK typings say `target`, which the deploy rejects. Header entries pass the schema but are ignored.
- **Spike-only code.** The spike-only parts are:
  - the objects `PW_Spike_Opportunity__c` and `PW_Spike_Session__c`;
  - the classes `PW_GuestSpikeController` and `PW_GuestSpikeLoginController`, and their tests;
  - the permission sets `PW_Spike_Admin` and `PW_Spike_Portal_User`;
  - `tests/spike`.

  Remove all of them when the real portal endpoints land. The spike tests insert their own records, because `PW_TestDataFactory` does not exist yet and the spike objects are not in the score.

## Follow-up: security rules for the real portal

The Movement 0 red team (`docs/security/m0-red-team.md`) found one problem in the spike's large org mode login that the spike code cannot carry forward. The spike endpoint (`PW_GuestSpikeLoginController`) is not on the integration branch, so the fix is written here as rules for the portal card that replaces it.

**F1. Large org mode login (RT-06).** The real login resource, a `PW_Guest*Resource` like every guest endpoint, must:

1. **Count every attempt before calling `Site.login`**, through `PW_RateLimiter`, success or failure:
   - per username: the SHA-256 digest of the trimmed, lowercased username, 5 attempts per 15 minutes and 20 per day;
   - per network: the subject `PW_SourceNetwork.subject` makes from `RestContext.request.remoteAddress` (an IPv6 address per /64, no address sharing one `unknown` count), 30 attempts per 15 minutes. Never read an IP address from a header the client sends, such as `X-Forwarded-For`.

   An attempt over either limit is refused with 429 and never reaches `Site.login`. This stops one password being sprayed across many usernames, which Salesforce's own per-user lockout does not.
2. **Give the same answer for every failure.** An unknown username, a wrong password, a locked or inactive user, and a user with no portal access all get one status and one body. Log no username and no password, only the username digest when a log needs one.
3. **Never hand the frontdoor URL to page script.** The URL `Site.login` returns carries a value that starts a session. The login page submits a plain HTML form (a top-level POST, not `fetch`), and on success the resource answers `303 See Other` with `Location` set to that URL, so the browser follows it and script never sees it. The URL never goes in a JSON body, a page variable, or browser history. If the site's API proxy cannot pass a 303 to a top-level navigation, stop and take it back to the conductor; do not fall back to returning the URL in JSON.
4. **Send `Cache-Control: no-store`** on every answer, success or failure.
5. **Take the username and password only from the POST body**, never the query string, and refuse values longer than the platform allows (username 80 characters, password 128).

**Tests the portal card must make pass.** Point `PW_LOGIN_PATH` at the real resource and run `tests/security/api`: `[RT-06] the large org mode login endpoint must rate-limit repeated failures` and `[RT-06] the large org mode login endpoint must not hand a frontdoor URL to page script` are red against the spike today and must be green against the real resource. Until then they are `test.todo`, tagged `@card:POR-001`, so they run without failing the suite; when the card is done, make them plain tests. `npm run generate:check` fails if POR-001 is marked done while they are still todo (`tests/security/README.md`). Add Apex tests for the two limits, with 200 usernames from one network.

## How to rerun the spike

Run these from the repo root, against your own scratch org (the Enterprise scratch definition, with Digital Experiences enabled).

```sh
# Build and deploy
(cd force-app/portal/main/default/uiBundles/PW_Portal && npm ci && npm run build)
sf project deploy start --source-dir force-app/portal --target-org <alias>

# Apex tests and the package-directory check
sf apex run test --class-names PW_GuestSpikeControllerTest --class-names PW_GuestSpikeLoginControllerTest \
  --code-coverage --target-org <alias>
sf project deploy validate --source-dir force-app/portal --target-org <alias> \
  --test-level RunSpecifiedTests --tests PW_GuestSpikeControllerTest --tests PW_GuestSpikeLoginControllerTest

# Data: assign PW_Spike_Admin to yourself and PW_Guest to the site guest user, then seed
sf apex run --file tests/spike/seed.apex --target-org <alias>   # prints PW_SPIKE_TOKEN and PW_SPIKE_RECORD_ID

# Browser checks (environment variables are documented in tests/spike/playwright.config.ts)
cd tests/spike && npm ci && npx playwright test

# Code Analyzer on the spike files
sf code-analyzer run --workspace force-app/portal --workspace tests/spike \
  --rule-selector Recommended --rule-selector AppExchange --severity-threshold 5
```

For large org mode, also do these before the Playwright run:

1. Create a portal user, following steps 7 to 9 above with the `PW Spike Portal User` permission set.
2. Set its password.
3. Export the large org mode environment variables: `PW_SPIKE_PORTAL_USERNAME`, `PW_SPIKE_PORTAL_PASSWORD`, and `PW_SPIKE_PORTAL_CONTACT_ID`.

To record the CORS-allowed result:

1. Add a CORS allowlist entry for `https://outside.example.test`.
2. Run the CORS test with `PW_SPIKE_EXPECT_CORS=allowed`.
3. Remove the entry.

Evidence files in `docs/decisions/0001/` are written by the tests. Org domains and record Ids are redacted as `<my-domain>` and `<id>`.

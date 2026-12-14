// Regression script for ASG-005 (API, through the Apex REST resources): See and change your schedule.
// Skeleton written by tools/generators/regression from the @card:ASG-005 scenarios in
// score/acceptance/asg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

//
// A47's calendar link, through the portal REST resource as Ana would call it; the helpers are in
// ASG-005.portal.ts, shared with the UI script.

import { expect, test } from '../../lib/fixtures.ts';
import { expectFeedFields, feedCall, feedStatus, keyOf, sha256Hex, signedInVolunteer } from './ASG-005.portal.ts';

test.describe('ASG-005 See and change your schedule', () => {
    test.fixme('A volunteer cancels a shift and the spot opens @card:ASG-005', { tag: '@api' }, async () => {
        // Tags: @card:ASG-005 @api @ui @op:Assignment.listMySchedule @op:Assignment.cancelMyAssignment @guest
        // Given a full Shift "Saturday Food Sort" in 5 days with 2 People Needed
        // And a volunteer "Ana Ruiz" with a Confirmed Assignment on it, signed in to the portal
        // When Ana opens My Schedule, presses Cancel on "Saturday Food Sort", and confirms
        // Then the page no longer lists the shift as upcoming
        // And Ana's Assignment has Status "Cancelled"
        // And the shift shows 1 Open Spot
    });

    test(
        'A volunteer adds their schedule to their phone calendar @card:ASG-005',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:ASG-005 @api @ui @op:Messaging.getMyCalendarFeed @op:Messaging.newMyCalendarFeed @guest
            // Given a volunteer "Ana Ruiz" with no calendar link, signed in to the portal
            // (her shifts in the feed are MSG-003's regression; this one checks the link)
            const { contactId, session } = await signedInVolunteer(orgApi);
            const before = await feedCall(orgApi, 'getMyCalendarFeed', session);
            expect(before).toEqual({ feedOn: false, feedUrl: null, createdOn: null });

            // When Ana opens My Schedule and presses Add to my calendar
            const made = await feedCall(orgApi, 'newMyCalendarFeed', session);

            // Then the answer holds her private calendar link once, an https address with a 43-character key
            expect(made.feedOn).toBe(true);
            expect(made.createdOn).toMatch(/^\d{4}-\d{2}-\d{2}$/);
            const key = keyOf(made.feedUrl ?? '');
            expect(new URL(made.feedUrl ?? '').protocol).toBe('https:');
            expect(key).toMatch(/^[A-Za-z0-9_-]{43}$/);

            // And Ana's Contact now has a Calendar Feed Digest (the key's SHA-256, never the key) and Made On today
            await expectFeedFields(orgApi, contactId, sha256Hex(key), made.createdOn);
            expect(await feedStatus(orgApi, made.feedUrl ?? '')).toBe(200);

            // When Ana leaves My Schedule and comes back
            const again = await feedCall(orgApi, 'getMyCalendarFeed', session);

            // Then her calendar link is on, made today, and the answer does not show the link
            expect(again).toEqual({ feedOn: true, feedUrl: null, createdOn: made.createdOn });
        }
    );

    test.fixme('A to-do shows a waiver to sign @card:ASG-005', { tag: '@api' }, async () => {
        // Tags: @card:ASG-005 @api @ui @op:Eligibility.getMyComplianceSummary @guest
        // Given a volunteer "Ana Ruiz" whose Waiver Signature for "General Waiver 2026" Expired yesterday, signed in to the portal
        // And Ana has a Confirmed Assignment in 5 days whose Role needs that waiver series
        // When Ana opens My Schedule
        // Then a to-do says to sign the waiver, with a link to sign it
        // And the shift shows that something is missing before she can serve
    });

    test('A volunteer replaces or turns off their calendar link @card:ASG-005', { tag: '@api' }, async ({ orgApi }) => {
        // Tags: @card:ASG-005 @api @ui @op:Messaging.newMyCalendarFeed @op:Messaging.turnOffMyCalendarFeed @guest @security
        // Given a volunteer "Ana Ruiz" with a calendar link, signed in to the portal
        const { contactId, session } = await signedInVolunteer(orgApi);
        const old = await feedCall(orgApi, 'newMyCalendarFeed', session);
        expect(await feedStatus(orgApi, old.feedUrl ?? '')).toBe(200);

        // When Ana opens My Schedule, presses Get a new link, and confirms that the old link will stop working
        const replaced = await feedCall(orgApi, 'newMyCalendarFeed', session);

        // Then the answer shows the new link once, and the old link answers 404
        expect(replaced.feedOn).toBe(true);
        expect(replaced.feedUrl).not.toBe(old.feedUrl);
        expect(await feedStatus(orgApi, replaced.feedUrl ?? '')).toBe(200);
        expect(await feedStatus(orgApi, old.feedUrl ?? '')).toBe(404);
        await expectFeedFields(orgApi, contactId, sha256Hex(keyOf(replaced.feedUrl ?? '')), replaced.createdOn);

        // When Ana presses Turn off and confirms
        const off = await feedCall(orgApi, 'turnOffMyCalendarFeed', session);

        // Then her calendar link is off (the page shows Add to my calendar), and the new link answers 404
        expect(off).toEqual({ feedOn: false, feedUrl: null, createdOn: null });
        expect(await feedCall(orgApi, 'getMyCalendarFeed', session)).toEqual(off);
        expect(await feedStatus(orgApi, replaced.feedUrl ?? '')).toBe(404);
        await expectFeedFields(orgApi, contactId, null, null);

        // And turning off a link that is already off changes nothing
        expect(await feedCall(orgApi, 'turnOffMyCalendarFeed', session)).toEqual(off);
    });
});

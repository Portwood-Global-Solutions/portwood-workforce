// Regression script for ASG-005 (UI, through the screens): See and change your schedule.
// Skeleton written by tools/generators/regression from the @card:ASG-005 scenarios in
// score/acceptance/asg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

//
// A47's calendar link on the portal page. The runner's admin makes Ana and her portal session (see
// ../../api/asg/ASG-005.portal.ts); the page gets the session the way Sign in leaves it, in this tab's
// sessionStorage, and sends it only in POST bodies.

import type { Page } from '@playwright/test';
import { expect, test } from '../../lib/fixtures.ts';
import { feedStatus, portalSite, signedInVolunteer } from '../../api/asg/ASG-005.portal.ts';

const SESSION_STORAGE_KEY = 'pw.portal.session';
const ON_TEXT = /Your calendar link is on\. You made it on .+\./;

/** Opens My Schedule as a signed-in Ana. */
async function openMySchedule(page: Page, site: string, session: string): Promise<void> {
    await page.addInitScript(([key, value]) => window.sessionStorage.setItem(key, value), [
        SESSION_STORAGE_KEY,
        session
    ] as const);
    await page.goto(`${site}/#/schedule`);
    await expect(page.getByRole('heading', { level: 1, name: 'My schedule' })).toBeVisible();
}

/** The link the page shows, read from its code box. */
async function shownLink(page: Page): Promise<string> {
    const link = page.getByRole('link', { name: 'Open in my calendar' });
    await expect(link).toBeVisible();
    return (await link.getAttribute('href')) ?? '';
}

test.describe('ASG-005 See and change your schedule', () => {
    test.fixme('A volunteer cancels a shift and the spot opens @card:ASG-005', { tag: '@ui' }, async () => {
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
        { tag: '@ui' },
        async ({ page, orgApi }) => {
            // Tags: @card:ASG-005 @api @ui @op:Messaging.getMyCalendarFeed @op:Messaging.newMyCalendarFeed @guest
            // Given a volunteer "Ana Ruiz" with no calendar link, signed in to the portal
            const { session } = await signedInVolunteer(orgApi);
            const site = await portalSite(orgApi);

            // When Ana opens My Schedule and presses Add to my calendar
            await openMySchedule(page, site, session);
            await expect(page.getByText('Your calendar link is off.')).toBeVisible();
            await page.getByRole('button', { name: 'Add to my calendar' }).click();

            // Then the page shows her private calendar link once, to copy or open, and says it is shown only once
            const link = await shownLink(page);
            expect(link).toMatch(/^https:\/\/.+\.ics$/);
            await expect(page.getByText(link)).toBeVisible();
            await expect(page.getByRole('button', { name: 'Copy link' })).toBeVisible();
            await expect(page.getByText('Copy this link now. We show it only once.')).toBeVisible();
            await expect(page.getByText(ON_TEXT)).toBeVisible();
            // (Her Contact's digest and Made On are checked in the API script.)
            expect(
                await page.evaluate(() => JSON.stringify({ ...window.localStorage, ...window.sessionStorage }))
            ).not.toContain(link);

            // When Ana leaves My Schedule and comes back
            await page.goto(`${site}/#/`);
            await page.goto(`${site}/#/schedule`);

            // Then the page says her calendar link is on, made today, with Get a new link and Turn off, and does not show the link
            await expect(page.getByText(ON_TEXT)).toBeVisible();
            await expect(page.getByRole('button', { name: 'Get a new link' })).toBeVisible();
            await expect(page.getByRole('button', { name: 'Turn off' })).toBeVisible();
            await expect(page.getByText(link)).toHaveCount(0);
            await expect(page.getByRole('link', { name: 'Open in my calendar' })).toHaveCount(0);
        }
    );

    test.fixme('A to-do shows a waiver to sign @card:ASG-005', { tag: '@ui' }, async () => {
        // Tags: @card:ASG-005 @api @ui @op:Eligibility.getMyComplianceSummary @guest
        // Given a volunteer "Ana Ruiz" whose Waiver Signature for "General Waiver 2026" Expired yesterday, signed in to the portal
        // And Ana has a Confirmed Assignment in 5 days whose Role needs that waiver series
        // When Ana opens My Schedule
        // Then a to-do says to sign the waiver, with a link to sign it
        // And the shift shows that something is missing before she can serve
    });

    test.fixme('My Schedule shows the too-late-to-cancel message @card:ASG-005', { tag: '@ui' }, async () => {
        // Tags: @card:ASG-005 @ui @op:Assignment.cancelMyAssignment @guest @negative
        // Given Ana is signed in and has My Schedule open
        // And the cancelMyAssignment call fails with "PW_Error_Asg_Too_Late_To_Cancel"
        // When Ana presses Cancel on a shift and confirms
        // Then the page shows the message for "PW_Error_Asg_Too_Late_To_Cancel" in plain words
        // And the shift stays on her list
        // And the page shows the same way for "PW_Error_Not_Found" and "PW_Error_Validation"
    });

    test.fixme('My Schedule with no session goes to Sign in @card:ASG-005', { tag: '@ui' }, async () => {
        // Tags: @card:ASG-005 @ui @guest @security
        // Given no portal session is stored in the browser
        // When a person opens My Schedule
        // Then the page sends them to Sign in
        // And no signed-in operation is called
        // And when a signed-in call answers 401, the stored session is cleared and Sign in is shown
        // And the session is sent only in the POST body, never in a URL or a log line
    });

    test.fixme(
        'My Schedule works by keyboard, on a small phone, and zoomed in @card:ASG-005',
        { tag: '@ui' },
        async () => {
            // Tags: @card:ASG-005 @ui @guest @a11y
            // Given Ana is signed in and has My Schedule open with 3 upcoming shifts
            // When Ana cancels a shift using only the keyboard at 320 px wide and again at 200% zoom
            // Then every control is reachable with visible focus and nothing is cut off
            // And axe finds no WCAG 2.1 AA violations
        }
    );

    test.fixme('A schedule of 200 shifts stays usable @card:ASG-005', { tag: '@ui' }, async () => {
        // Tags: @card:ASG-005 @ui @op:Assignment.listMySchedule @guest @bulk
        // Given Ana is signed in and has 200 Confirmed Assignments in the next year
        // When Ana opens My Schedule
        // Then the list is paged and in date order
        // And every shift can be reached by keyboard
    });

    test(
        'A volunteer replaces or turns off their calendar link @card:ASG-005',
        { tag: '@ui' },
        async ({ page, orgApi }) => {
            // Tags: @card:ASG-005 @api @ui @op:Messaging.newMyCalendarFeed @op:Messaging.turnOffMyCalendarFeed @guest @security
            // Given a volunteer "Ana Ruiz" with a calendar link, signed in to the portal
            const { session } = await signedInVolunteer(orgApi);
            const site = await portalSite(orgApi);
            await openMySchedule(page, site, session);
            await page.getByRole('button', { name: 'Add to my calendar' }).click();
            const old = await shownLink(page);

            // When Ana opens My Schedule, presses Get a new link, and confirms that the old link will stop working
            await page.reload();
            await page.getByRole('button', { name: 'Get a new link' }).click();
            const confirmNew = page.getByRole('dialog', { name: 'Get a new calendar link?' });
            await expect(confirmNew).toContainText('Your old link will stop working');
            await confirmNew.getByRole('button', { name: 'Get a new link' }).click();
            await expect(confirmNew).toBeHidden();

            // Then the page shows the new link once, and the old link answers 404
            const replaced = await shownLink(page);
            expect(replaced).not.toBe(old);
            await expect(page.getByText('Copy this link now. We show it only once.')).toBeVisible();
            expect(await feedStatus(orgApi, old)).toBe(404);
            expect(await feedStatus(orgApi, replaced)).toBe(200);

            // When Ana presses Turn off and confirms
            await page.getByRole('button', { name: 'Turn off' }).click();
            const confirmOff = page.getByRole('dialog', { name: 'Turn off your calendar link?' });
            await expect(confirmOff).toContainText('Calendars that use your link will stop updating.');
            await confirmOff.getByRole('button', { name: 'Turn off' }).click();

            // Then the page says her calendar link is off and shows Add to my calendar
            await expect(page.getByText('Your calendar link is off.')).toBeVisible();
            await expect(page.getByRole('button', { name: 'Add to my calendar' })).toBeVisible();
            await expect(page.getByText(replaced)).toHaveCount(0);

            // And the new link answers 404
            expect(await feedStatus(orgApi, replaced)).toBe(404);
        }
    );
});

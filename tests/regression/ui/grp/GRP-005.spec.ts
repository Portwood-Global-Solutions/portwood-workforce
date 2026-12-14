// Regression script for GRP-005 (UI, through the screens): Plan a company team day.
// Skeleton written by tools/generators/regression from the @card:GRP-005 scenarios in
// score/acceptance/grp.feature; filled in by GRP-010. Drives the Team days screens
// (score/screens/team-days.yaml: #/groups/team-days, its Make shift wizard, and #/groups/partner-report)
// in the run's admin browser session (see consoleAs). The API half of each scenario is
// tests/regression/api/grp/GRP-005.spec.ts; the Givens use its helpers (api/grp/groups.ts).
// Every word on screen comes from score/labels through label().

import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import type { Locator, Page } from '@playwright/test';
import { REPO_ROOT } from '../../../journeys/lib/capture.ts';
import type { OrgSession } from '../../../journeys/lib/org-auth.ts';
import { openConsole } from '../../lib/console.ts';
import { expect, test } from '../../lib/fixtures.ts';
import { errorLabel, label, labelPattern } from '../../lib/labels.ts';
import { DONE, REVIEW, runBlueButton, runKeyboardOnly, waitForStep } from '../../lib/wizard.ts';
import {
    company,
    count,
    create,
    createMany,
    daysFromToday,
    partner,
    programWithRole,
    query,
    remove,
    RUN,
    teamDayRequest,
    type TeamDayView
} from '../../api/grp/groups.ts';

const TEAM_DAYS = 'groups/team-days';

/**
 * The Console on a route, in the run's signed-in browser page. The persona users have no password,
 * and frontdoor sends a new user to Change Your Password, so the screens are driven by the org admin
 * (PW_Admin holds every coordinator right).
 */
async function consoleAs(page: Page, org: OrgSession, route: string): Promise<void> {
    await openConsole(page, org, route);
}

/** A table's body row whose row header is exactly `name`, paging forward with Next until it shows. */
async function findRow(page: Page, name: string): Promise<Locator> {
    const main = page.getByRole('main');
    for (let pages = 0; pages < 40; pages += 1) {
        await expect(main.locator('table[aria-busy]')).toHaveCount(0, { timeout: 30_000 });
        const row = main.getByRole('row').filter({ has: page.getByRole('rowheader', { name, exact: true }) });
        if ((await row.count()) > 0) {
            return row.first();
        }
        const forward = main.getByRole('button', { name: label('teamDays.list.next'), exact: true });
        if ((await forward.count()) === 0 || (await forward.isDisabled())) {
            break;
        }
        await forward.click();
    }
    throw new Error(`No row "${name}" on any page of the list.`);
}

/** The Make shift link of a request's row. */
function makeShiftFor(row: Locator, companyName: string): Locator {
    return row.getByRole('link', { name: label('teamDays.list.makeShiftFor', { company: companyName }) });
}

/** The words the page shows in its notices, for an error message. */
async function noticeText(scope: Locator): Promise<string> {
    const texts = await scope.locator('.pw-notice, [role="alert"]').allInnerTexts();
    return texts.join(' / ').trim() || 'no message shown';
}

/** Waits for the Make shift wizard's first step, or says what the screen shows instead. */
async function wizardStarts(page: Page): Promise<void> {
    try {
        const first = await waitForStep(page);
        expect(first === DONE ? DONE : first.id).toBe('program');
    } catch {
        throw new Error(
            `Make shift did not open its wizard. The screen says: ${await noticeText(page.getByRole('main'))}`
        );
    }
}

/** Whether the focused element shows a focus ring: :focus-visible, with an outline or a box shadow. */
async function focusRingShows(page: Page): Promise<boolean> {
    return page.evaluate(() => {
        const active = document.activeElement;
        if (!active || active === document.body || !active.matches(':focus-visible')) {
            return false;
        }
        const style = getComputedStyle(active);
        const outline = style.outlineStyle !== 'none' && parseFloat(style.outlineWidth) > 0;
        return outline || style.boxShadow !== 'none';
    });
}

/**
 * Presses `key` (Tab, or Shift+Tab to go back) until focus lands on `target`, checking that every
 * control inside the main area it passes shows a focus ring. Returns the names of those controls.
 */
async function tabTo(page: Page, target: Locator, what: string, key = 'Tab', maxTabs = 250): Promise<string[]> {
    const reached: string[] = [];
    for (let presses = 0; presses <= maxTabs; presses += 1) {
        if (await target.evaluate((node) => node === document.activeElement)) {
            expect(await focusRingShows(page), `focus on ${what} shows a ring`).toBe(true);
            return reached;
        }
        const inMain = await page.evaluate(() => {
            const active = document.activeElement;
            return active && active.closest('main')
                ? (active.getAttribute('aria-label') ?? active.textContent ?? '').trim()
                : null;
        });
        if (inMain !== null) {
            reached.push(inMain);
            expect(await focusRingShows(page), `focus on "${inMain}" shows a ring`).toBe(true);
        }
        await page.keyboard.press(key);
    }
    throw new Error(`${key} never reached ${what}.`);
}

/** axe-core, read once from node_modules. */
let axeSource: string | undefined;

/** Runs axe on the page for WCAG 2.1 A and AA, and returns each violation as one line. */
async function axeViolations(page: Page): Promise<string[]> {
    axeSource ??= readFileSync(join(REPO_ROOT, 'node_modules', 'axe-core', 'axe.min.js'), 'utf8');
    await page.evaluate(axeSource);
    return page.evaluate(async () => {
        const axe = (
            window as unknown as {
                axe: {
                    run: (
                        context: unknown,
                        options: unknown
                    ) => Promise<{ violations: Array<{ id: string; help: string; nodes: unknown[] }> }>;
                };
            }
        ).axe;
        const result = await axe.run(document, {
            runOnly: { type: 'tag', values: ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa'] }
        });
        return result.violations.map((v) => `${v.id}: ${v.help} (${v.nodes.length})`);
    });
}

/** The YYYY-MM-DD of a date as the page wrote it in words (for example January 13, 2027). */
function isoOfShown(shown: string): string {
    const day = new Date(shown);
    const month = String(day.getMonth() + 1).padStart(2, '0');
    const date = String(day.getDate()).padStart(2, '0');
    return `${day.getFullYear()}-${month}-${date}`;
}

test.describe('GRP-005 Plan a company team day', () => {
    test(
        'A coordinator turns a request into a shift for 12 people @card:GRP-005',
        { tag: '@ui' },
        async ({ page, org, orgApi }) => {
            // Tags: @card:GRP-005 @api @ui @op:Groups.listTeamDayRequests @op:Groups.convertTeamDay
            // Given a coordinator in the Console
            // And a Program "Food Bank" that is Active
            const foodBank = await programWithRole(orgApi, 'Food Bank', 'Sorter');
            // And a Team Day Request from "Acme Logistics" for 12 people with Status "New"
            const acme = company('Acme Logistics');
            const requestId = await teamDayRequest(orgApi, acme, 'New');
            // When the coordinator opens Groups, clicks Team days, clicks the Acme request, picks 9:00 to 12:00 on 30 days from today in "Food Bank", and clicks Make shift
            // (score/screens/team-days.yaml puts Team days in the Events section of the menu.)
            await consoleAs(page, org, 'groups');
            await page
                .getByRole('navigation', { name: label('common.shell.nav.label') })
                .getByRole('link', { name: label('console.menu.section.events') })
                .click();
            await page
                .getByRole('navigation')
                .getByRole('link', { name: label('teamDays.menu'), exact: true })
                .click();
            await expect(page.getByRole('heading', { level: 1, name: label('teamDays.menu') })).toBeVisible();
            const row = await findRow(page, acme);
            await expect(row).toContainText(label('teamDays.status.new'));
            await makeShiftFor(row, acme).click();
            await wizardStarts(page);
            await expect(page.getByRole('main')).toContainText(
                label('teamDays.wizard.for', { company: acme, people: 12 })
            );
            const visited = await runBlueButton(
                page,
                {
                    program: { programId: foodBank.programId },
                    when: { date: daysFromToday(30), start: '09:00', end: '12:00' }
                },
                REVIEW
            );
            expect(visited).toEqual(['program', 'role', 'when', 'spots', 'eventName', REVIEW]);
            const review = await waitForStep(page, 'eventName');
            if (review === DONE) {
                throw new Error('The wizard skipped the review step.');
            }
            await expect(review.form).toContainText(label('teamDays.wizard.review.spots', { spots: 12 }));
            await expect(review.go).toHaveText(label('common.action.publish'));
            await review.go.click();
            expect(await waitForStep(page, REVIEW)).toBe(DONE);
            const done = page.locator('[data-pw-wizard-done]');
            await expect(done).toContainText(label('teamDays.wizard.done', { company: acme }));
            // Then the request shows Status "Scheduled"
            const [request] = await query<{ PW_Status__c: string; PW_Event__c: string | null }>(
                orgApi,
                `SELECT PW_Status__c, PW_Event__c FROM PW_Team_Day_Request__c WHERE Id = '${requestId}'`
            );
            expect(request.PW_Status__c).toBe('Scheduled');
            // And an Event for Acme exists with Reserved Spots 12
            expect(request.PW_Event__c).toBeTruthy();
            const [event] = await query<{ PW_Reserved_Spots__c: number }>(
                orgApi,
                `SELECT PW_Reserved_Spots__c FROM PW_Event__c WHERE Id = '${request.PW_Event__c}'`
            );
            expect(event.PW_Reserved_Spots__c).toBe(12);
            // And a Shift for that event with People Needed 12 exists
            expect(
                await count(
                    orgApi,
                    `SELECT Id FROM PW_Shift__c WHERE PW_Event__c = '${request.PW_Event__c}' AND PW_Capacity__c = 12`
                )
            ).toBe(1);
            // And the screen links to the new event
            await expect(
                done
                    .getByRole('button', { name: label('teamDays.wizard.next.event') })
                    .or(done.getByRole('link', { name: label('teamDays.wizard.next.event') }))
            ).toBeVisible();
            await consoleAs(page, org, TEAM_DAYS);
            await page.getByRole('main').getByLabel(label('teamDays.list.show')).selectOption('all');
            const planned = await findRow(page, acme);
            await expect(planned).toContainText(label('teamDays.status.scheduled'));
            await expect(
                planned.getByRole('link', { name: label('teamDays.list.openEventFor', { company: acme }) })
            ).toHaveAttribute('href', new RegExp(`/lightning/r/PW_Event__c/${request.PW_Event__c}/view$`));
        }
    );

    test('A request for a closed date is flagged @card:GRP-005', { tag: '@ui' }, async ({ page, org, orgApi }) => {
        // Tags: @card:GRP-005 @api @ui @op:Groups.listTeamDayRequests
        // Given a coordinator in the Console
        // And a Closed Date 30 days from today for all locations, Reason "Holiday"
        const closedOn = daysFromToday(30);
        const closedId = await create(orgApi, 'PW_Closed_Date__c', {
            Name: 'Holiday',
            PW_Date__c: closedOn,
            PW_Reason__c: 'Holiday'
        });
        try {
            // And a Team Day Request from "Acme Logistics" whose dates run from 30 to 37 days from today
            const acme = company('Acme Logistics');
            const requestId = await teamDayRequest(orgApi, acme, 'New');
            // When the coordinator opens the Team days list
            const listed = page.waitForResponse(
                (response) => response.url().includes('listTeamDayRequests') && response.status() === 200,
                { timeout: 60_000 }
            );
            await consoleAs(page, org, TEAM_DAYS);
            const rows = (await (await listed).json()) as TeamDayView[];
            // Then listTeamDayRequests gives the Acme request closedDays with 30 days from today and reason "Holiday"
            const view = rows.find((one) => one.requestId === requestId);
            expect(view?.closedDays).toContainEqual({ closedOn, reason: 'Holiday' });
            // And the Acme request shows a flag that 30 days from today is a closed date ("Holiday")
            const row = await findRow(page, acme);
            const flag = row.locator('.pw-team-days__closed');
            await expect(flag).toHaveCount(1);
            const words = (await flag.innerText()).trim();
            const match = labelPattern('teamDays.list.closed', { reason: 'Holiday' }).exec(words);
            expect(match, `"${words}" names the closed day and its reason`).not.toBeNull();
            expect(isoOfShown(match?.[1] ?? '')).toBe(closedOn);
            // And the flag uses words and an icon, not color alone
            await expect(flag.locator('svg')).toHaveCount(1);
        } finally {
            await remove(orgApi, 'PW_Closed_Date__c', closedId);
        }
    });

    test(
        'The partner report shows hours by the team @card:GRP-005',
        { tag: '@ui' },
        async ({ page, org, asPersona }) => {
            // Tags: @card:GRP-005 @api @ui @op:Groups.getPartnerReport
            // Given a coordinator in the Console
            const casey = await asPersona('Casey Coordinator');
            // And an Account "Acme Logistics" with Corporate Partner checked and Match per Hour 10.00
            // And its three volunteers have 20 Approved hours this month
            const acme = company('Acme Logistics');
            await partner(casey.api, acme, 10, [
                [5, 'Approved'],
                [7, 'Approved'],
                [8, 'Approved']
            ]);
            // When the coordinator opens Team days and clicks Partner report for this month
            await consoleAs(page, org, TEAM_DAYS);
            await page
                .getByRole('main')
                .getByRole('link', { name: label('teamDays.list.report') })
                .click();
            await expect(page.getByRole('heading', { level: 1, name: label('teamDays.report.title') })).toBeVisible();
            // Then the report shows "Acme Logistics" with 3 volunteers, 20 hours, and a matching amount of 200.00
            const row = await findRow(page, acme);
            const cells = row.locator('td');
            await expect(cells.nth(0)).toHaveText('3');
            await expect(cells.nth(1)).toHaveText('20');
            await expect(cells.nth(2)).toHaveText('10.00');
            await expect(cells.nth(3)).toHaveText('200.00');
        }
    );

    test(
        'The team day screen explains a request that is gone @card:GRP-005',
        { tag: '@ui' },
        async ({ page, org, orgApi }) => {
            // Tags: @card:GRP-005 @api @ui @op:Groups.convertTeamDay @negative
            // Given a coordinator in the Console on the Team days list
            const foodBank = await programWithRole(orgApi, 'Food Bank', 'Sorter');
            const acme = company('Acme Logistics');
            const requestId = await teamDayRequest(orgApi, acme, 'New');
            await consoleAs(page, org, TEAM_DAYS);
            const row = await findRow(page, acme);
            // And the Acme request was deleted after the list loaded
            await remove(orgApi, 'PW_Team_Day_Request__c', requestId);
            // When the coordinator clicks Make shift for it
            await makeShiftFor(row, acme).click();
            // Then the step shows the message for "PW_Error_Not_Found" in plain words
            await expect(page.getByRole('main')).toContainText(errorLabel('PW_Error_Not_Found'), { timeout: 30_000 });
            // And no Event is created
            expect(
                await count(orgApi, `SELECT Id FROM PW_Event__c WHERE PW_Program__c = '${foodBank.programId}'`)
            ).toBe(0);
        }
    );

    test('The team day screen works by keyboard alone @card:GRP-005', { tag: '@ui' }, async ({ page, org, orgApi }) => {
        // Tags: @card:GRP-005 @ui @a11y
        // Given a coordinator in the Console with 200 Team Day Requests made by the factory
        const open = "SELECT Id FROM PW_Team_Day_Request__c WHERE PW_Status__c IN ('New', 'In Review')";
        const have = await count(orgApi, open);
        if (have < 200) {
            await createMany(
                orgApi,
                'PW_Team_Day_Request__c',
                Array.from({ length: 200 - have }, (_, i) => ({
                    PW_Company_Name__c: `Factory Company ${RUN} ${String(i).padStart(3, '0')}`,
                    PW_Headcount__c: 5 + (i % 20),
                    PW_Earliest_Date__c: daysFromToday(60 + (i % 90)),
                    PW_Latest_Date__c: daysFromToday(67 + (i % 90)),
                    PW_Status__c: 'New'
                }))
            );
        }
        const foodBank = await programWithRole(orgApi, 'Food Bank', 'Sorter');
        const acme = company('Keyboard Logistics');
        await teamDayRequest(orgApi, acme, 'New');
        await consoleAs(page, org, TEAM_DAYS);
        const main = page.getByRole('main');
        await expect(main.locator('table[aria-busy]')).toHaveCount(0, { timeout: 30_000 });
        // And the list of 200 requests is paged and sortable
        const caption = (await main.locator('caption').first().innerText()).trim();
        const listed = Number(labelPattern('teamDays.list.caption').exec(caption)?.[1]?.replace(/\D/g, ''));
        expect(listed, `"${caption}" counts the requests`).toBeGreaterThanOrEqual(200);
        await expect(main.locator('tbody tr')).toHaveCount(25);
        // Then every control is reached with Tab and shows a visible focus ring
        const sortButton = main.getByRole('button', { name: label('teamDays.list.sort.soonest') });
        const reached = await tabTo(page, sortButton, 'the sort button');
        expect(reached).toContain(label('teamDays.list.report'));
        await page.keyboard.press('Enter');
        await expect(main.getByRole('button', { name: label('teamDays.list.sort.latest') })).toBeFocused();
        await expect(main.locator('table[aria-busy]')).toHaveCount(0);
        const firstDates = (await main.locator('tbody tr td:nth-of-type(2) > div > span:first-child').allInnerTexts())
            .map((text) => text.trim())
            .filter((text) => text !== label('teamDays.list.noDates'))
            .map((text) => isoOfShown(labelPattern('teamDays.list.dateRange').exec(text)?.[1] ?? text));
        expect(firstDates.length).toBeGreaterThan(1);
        expect(firstDates).toEqual([...firstDates].sort().reverse());
        await page.keyboard.press('Enter');
        await expect(main.getByRole('button', { name: label('teamDays.list.sort.soonest') })).toBeFocused();
        // And axe finds no WCAG 2.1 AA violations
        expect(await axeViolations(page), 'axe on the Team days list').toEqual([]);
        // When the coordinator turns one request into a shift using only the keyboard
        const next = main.getByRole('button', { name: label('teamDays.list.next'), exact: true });
        const link = main.getByRole('link', { name: label('teamDays.list.makeShiftFor', { company: acme }) });
        let pages = 0;
        while ((await link.count()) === 0) {
            pages += 1;
            if (pages > 40 || (await next.isDisabled())) {
                throw new Error(`No Make shift for ${acme} on any page.`);
            }
            await tabTo(page, next, 'the Next page button');
            await page.keyboard.press('Enter');
            await expect(main).toContainText(
                label('teamDays.list.page', { page: pages + 1, pages: Math.ceil(listed / 25) })
            );
        }
        await tabTo(page, link, `Make shift for ${acme}`, pages > 0 ? 'Shift+Tab' : 'Tab');
        await page.keyboard.press('Enter');
        await wizardStarts(page);
        expect(await axeViolations(page), 'axe on the Make shift wizard').toEqual([]);
        const visited = await runKeyboardOnly(page, { program: { programId: foodBank.programId } });
        expect(visited).toEqual(['program', 'role', 'when', 'spots', 'eventName', REVIEW]);
        await expect(page.locator('[data-pw-wizard-done]')).toContainText(
            label('teamDays.wizard.done', { company: acme })
        );
    });
});

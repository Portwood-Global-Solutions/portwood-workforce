// Regression script for GRP-004 (UI, through the screens): Manage groups and families.
// Skeleton written by tools/generators/regression from the @card:GRP-004 scenarios in
// score/acceptance/grp.feature; filled in by GRP-010. Drives the Groups screens
// (score/screens/groups.yaml: #/groups, #/groups/new, #/groups/view) in the run's admin browser
// session (see consoleAs), with the Givens made by Casey Coordinator. The API half of each scenario
// is tests/regression/api/grp/GRP-004.spec.ts; the Givens use its helpers (api/grp/groups.ts).
// Every word on screen comes from score/labels through label().

import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import type { Locator, Page } from '@playwright/test';
import { REPO_ROOT } from '../../../journeys/lib/capture.ts';
import type { OrgApi, OrgSession } from '../../../journeys/lib/org-auth.ts';
import { openConsole } from '../../lib/console.ts';
import { expect, test } from '../../lib/fixtures.ts';
import { errorLabel, label, labelPattern } from '../../lib/labels.ts';
import { DONE, REVIEW, runBlueButton, runKeyboardOnly, waitForStep, type WizardStep } from '../../lib/wizard.ts';
import {
    addMembers,
    count,
    createMany,
    membersOf,
    person,
    query,
    RUN,
    saveGroup,
    yearsAgo
} from '../../api/grp/groups.ts';

const GROUPS = 'groups';

interface View {
    page: Page;
    org: OrgSession;
}

/**
 * The Console on a route, in the run's signed-in browser page. The persona users have no password,
 * and frontdoor sends a new user to Change Your Password, so the screens are driven by the org admin
 * (PW_Admin holds every coordinator right); the Givens are still made by Casey Coordinator.
 */
async function consoleAs(page: Page, org: OrgSession, route: string): Promise<View> {
    await openConsole(page, org, route);
    return { page, org };
}

/** A table's body row whose row header is exactly `name`, paging forward with Next until it shows. */
async function findRow(page: Page, name: string, next: string): Promise<Locator> {
    const main = page.getByRole('main');
    for (let pages = 0; pages < 40; pages += 1) {
        await expect(main.locator('table[aria-busy]')).toHaveCount(0, { timeout: 30_000 });
        const row = main.getByRole('row').filter({ has: page.getByRole('rowheader', { name, exact: true }) });
        if ((await row.count()) > 0) {
            return row.first();
        }
        const forward = main.getByRole('button', { name: next, exact: true });
        if ((await forward.count()) === 0 || (await forward.isDisabled())) {
            break;
        }
        await forward.click();
    }
    throw new Error(`No row "${name}" on any page of the list.`);
}

/** Opens the Groups list, newest first, and finds a group's row. */
async function groupRow({ page, org }: View, name: string): Promise<Locator> {
    await openConsole(page, org, GROUPS);
    const main = page.getByRole('main');
    await main.getByLabel(label('groups.list.sort')).selectOption('Newest');
    return findRow(page, name, label('groups.list.next'));
}

/** Opens one group from the Groups list, as a coordinator does. */
async function openGroup(view: View, name: string): Promise<void> {
    const { page } = view;
    const row = await groupRow(view, name);
    await row.getByRole('link', { name: label('groups.list.openFor', { name }) }).click();
    await expect(page.getByRole('heading', { level: 1, name })).toBeVisible({ timeout: 30_000 });
}

/** The plain words a Notice shows inside `scope`, for an error message. */
async function noticeText(scope: Locator): Promise<string> {
    const texts = await scope.locator('.pw-notice').allInnerTexts();
    return texts.join(' / ').trim() || 'no message shown';
}

/** The adder: Find someone, search, pick the person by their Id, pick their part, and Add person. */
async function addFound(scope: Locator, search: string, contactId: string, role: string): Promise<void> {
    await scope.getByRole('radio', { name: label('groups.adder.find') }).check();
    await scope.getByLabel(label('groups.adder.search')).fill(search);
    await scope.getByRole('button', { name: label('groups.adder.searchButton') }).click();
    const pick = scope.locator(`input[type="radio"][name="personPick"][value="${contactId}"]`);
    try {
        await pick.waitFor({ timeout: 20_000 });
    } catch {
        throw new Error(`Searching "${search}" did not list the person. The adder says: ${await noticeText(scope)}`);
    }
    await pick.check();
    await scope.getByLabel(label('groups.adder.role')).selectOption(role);
    await scope.getByRole('button', { name: label('groups.adder.add') }).click();
}

/** The adder: Someone new, with a first and last name, a birthdate, and a part, then Add person. */
async function addNew(scope: Locator, first: string, last: string, birthdate: string, role: string): Promise<void> {
    await scope.getByRole('radio', { name: label('groups.adder.new') }).check();
    await scope.getByLabel(label('groups.adder.firstName')).fill(first);
    await scope.getByLabel(label('groups.adder.lastName')).fill(last);
    await scope.getByLabel(label('groups.adder.birthdate')).fill(birthdate);
    await scope.getByLabel(label('groups.adder.role')).selectOption(role);
    await scope.getByRole('button', { name: label('groups.adder.add') }).click();
}

/** The Id of a group Casey made, by its unique name. */
async function groupByName(api: OrgApi, name: string): Promise<{ Id: string; PW_Group_Type__c: string }> {
    const rows = await query<{ Id: string; PW_Group_Type__c: string }>(
        api,
        `SELECT Id, PW_Group_Type__c FROM PW_Volunteer_Group__c WHERE Name = '${name}'`
    );
    expect(rows, `one Volunteer Group "${name}"`).toHaveLength(1);
    return rows[0];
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
 * Presses Tab from where focus is until it lands on `target`, checking that every control inside
 * the main area it passes shows a focus ring. Returns the names of the controls in the main area it reached.
 */
async function tabTo(page: Page, target: Locator, what: string, maxTabs = 250): Promise<string[]> {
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
        await page.keyboard.press('Tab');
    }
    throw new Error(`Tab never reached ${what}.`);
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

test.describe('GRP-004 Manage groups and families', () => {
    test(
        'A coordinator creates a family with three members @card:GRP-004',
        { tag: '@ui' },
        async ({ page, org, asPersona, orgApi }) => {
            // Tags: @card:GRP-004 @api @ui @op:Groups.saveGroup @op:Groups.addMembers
            // Given a coordinator in the Console
            const casey = await asPersona('Casey Coordinator');
            // And adult volunteers "Maria Rivera" and "Carlos Rivera"
            const last = `Rivera ${RUN}a`;
            const maria = await person(casey.api, `Maria ${last}`, { birthdate: yearsAgo(40) });
            const carlos = await person(casey.api, `Carlos ${last}`, { birthdate: yearsAgo(42) });
            const name = `Rivera Family ${RUN}`;
            // When the coordinator opens Groups, clicks New Group, names it "Rivera Family", picks the type Family, adds Maria as leader, Carlos as member, and "Leo Rivera" born 15 years ago as a minor with Maria as guardian, and clicks Publish on the review step
            const view = await consoleAs(page, org, GROUPS);
            await expect(page.getByRole('heading', { level: 1, name: label('groups.menu') })).toBeVisible();
            await page
                .getByRole('main')
                .getByRole('link', { name: label('groups.list.new') })
                .first()
                .click();
            await runBlueButton(page, { details: { groupName: name, kind: 'Family' } }, 'members');
            const members = (await waitForStep(page, 'details')) as WizardStep;
            await addFound(members.form, last, maria, 'Leader');
            await addFound(members.form, last, carlos, 'Member');
            await addNew(members.form, 'Leo', last, yearsAgo(15), 'Minor');
            await expect(members.form.getByRole('table')).toContainText(`Leo ${last}`);
            await members.go.click();
            const review = await waitForStep(page, 'members');
            if (review === DONE || review.id !== REVIEW) {
                throw new Error('The wizard did not reach the review step.');
            }
            await expect(review.form).toContainText(label('groups.wizard.review.leader', { name: `Maria ${last}` }));
            await expect(review.go).toHaveText(label('common.action.publish'));
            await review.go.click();
            expect(await waitForStep(page, REVIEW)).toBe(DONE);
            await expect(page.locator('[data-pw-wizard-done]')).toContainText(
                label('groups.wizard.done', { name, count: 3 })
            );
            // Then a Volunteer Group "Rivera Family" with Group Type "Family" exists
            const group = await groupByName(orgApi, name);
            expect(group.PW_Group_Type__c).toBe('Family');
            // And it has 3 Group Member records: Maria "Leader", Carlos "Member", and Leo "Minor"
            const rows = await membersOf(orgApi, group.Id);
            const [leo] = await query<{ Id: string }>(
                orgApi,
                `SELECT Id FROM Contact WHERE FirstName = 'Leo' AND LastName = '${last}' ORDER BY CreatedDate DESC LIMIT 1`
            );
            expect(new Map(rows.map((row) => [row.PW_Contact__c, row.PW_Member_Type__c]))).toEqual(
                new Map([
                    [maria, 'Leader'],
                    [carlos, 'Member'],
                    [leo?.Id, 'Minor']
                ])
            );
            // And the Groups list shows "Rivera Family" with 3 members
            const row = await groupRow(view, name);
            await expect(row.locator('td').nth(2)).toHaveText('3');
        }
    );

    test('A group leader is named @card:GRP-004', { tag: '@ui' }, async ({ page, org, asPersona, orgApi }) => {
        // Tags: @card:GRP-004 @api @ui @op:Groups.saveGroup
        // Given a coordinator in the Console
        const casey = await asPersona('Casey Coordinator');
        // And a Volunteer Group "Oak Street Neighbors" of Group Type "Community Group" with members "Ana Ruiz" and "Ben Cole" and no leader picked yet
        const name = `Oak Street Neighbors ${RUN}b`;
        const oak = await saveGroup(casey, name, 'Community Group');
        const ana = await person(casey.api, `Ana Ruiz${RUN}b`, { birthdate: yearsAgo(30) });
        const ben = await person(casey.api, `Ben Cole${RUN}b`, { birthdate: yearsAgo(31) });
        await addMembers(casey, oak.groupId, [
            { contactId: ana, role: 'Member' },
            { contactId: ben, role: 'Member' }
        ]);
        const view = await consoleAs(page, org, GROUPS);
        // When the coordinator opens the group, picks Ana as the leader, and saves
        await openGroup(view, name);
        const main = page.getByRole('main');
        await expect(main).toContainText(label('groups.group.leader.none'));
        await main.getByLabel(label('groups.group.leader.field')).selectOption(ana);
        await main.getByRole('button', { name: label('groups.group.leader.save') }).click();
        // Then the group's Leader is Ana
        await expect(main).toContainText(label('groups.group.leader.current', { name: `Ana Ruiz${RUN}b` }), {
            timeout: 30_000
        });
        const [saved] = await query<{ PW_Leader__c: string }>(
            orgApi,
            `SELECT PW_Leader__c FROM PW_Volunteer_Group__c WHERE Id = '${oak.groupId}'`
        );
        expect(saved.PW_Leader__c).toBe(ana);
        // And Ana's Group Member record has Member Type "Leader"
        const rows = await membersOf(orgApi, oak.groupId);
        expect(rows.filter((row) => row.PW_Contact__c === ana).map((row) => row.PW_Member_Type__c)).toEqual(['Leader']);
        // And the screen shows Ana as the leader, who can sign up members in the portal
        const anaRow = main.getByRole('row').filter({ has: page.getByRole('rowheader', { name: `Ana Ruiz${RUN}b` }) });
        await expect(anaRow).toContainText(label('groups.role.leader'));
    });

    test(
        'A person can be in more than one group @card:GRP-004',
        { tag: '@ui' },
        async ({ page, org, asPersona, orgApi }) => {
            // Tags: @card:GRP-004 @api @ui @op:Groups.addMembers
            // Given a coordinator in the Console
            const casey = await asPersona('Casey Coordinator');
            // And "Ana Ruiz" is a member of "Rivera Family"
            const anaName = `Ana Ruiz${RUN}c`;
            const ana = await person(casey.api, anaName, { birthdate: yearsAgo(30) });
            const riveraName = `Rivera Family ${RUN}c`;
            const rivera = await saveGroup(casey, riveraName, 'Family', await person(casey.api, `Maria Rivera${RUN}c`));
            await addMembers(casey, rivera.groupId, [{ contactId: ana, role: 'Member' }]);
            // And a Volunteer Group "Oak Street Neighbors"
            const oakName = `Oak Street Neighbors ${RUN}c`;
            const oak = await saveGroup(casey, oakName, 'Community Group');
            // When the coordinator opens "Oak Street Neighbors", clicks Add member, picks Ana, and saves
            const view = await consoleAs(page, org, GROUPS);
            await openGroup(view, oakName);
            const main = page.getByRole('main');
            await addFound(main, anaName, ana, 'Member');
            await expect(main.getByRole('rowheader', { name: anaName, exact: true })).toBeVisible({ timeout: 30_000 });
            // Then Ana has two Group Member records, one in each group
            const [records] = await query<{ expr0: number }>(
                orgApi,
                `SELECT COUNT(Id) FROM PW_Group_Member__c WHERE PW_Contact__c = '${ana}'`
            );
            expect(records.expr0).toBe(2);
            expect((await membersOf(orgApi, oak.groupId)).filter((row) => row.PW_Contact__c === ana)).toHaveLength(1);
            expect((await membersOf(orgApi, rivera.groupId)).filter((row) => row.PW_Contact__c === ana)).toHaveLength(
                1
            );
            // And "Rivera Family" still lists Ana
            await openGroup(view, riveraName);
            await expect(page.getByRole('main').getByRole('rowheader', { name: anaName, exact: true })).toBeVisible();
        }
    );

    test(
        'The groups screen explains why a minor cannot be added @card:GRP-004',
        { tag: '@ui' },
        async ({ page, org, asPersona, orgApi }) => {
            // Tags: @card:GRP-004 @api @ui @op:Groups.addMembers @negative
            // Given a coordinator in the Console
            const casey = await asPersona('Casey Coordinator');
            // And a Volunteer Group "Northside High Key Club" with no guardian of "Leo Rivera" in it
            const name = `Northside High Key Club ${RUN}d`;
            const club = await saveGroup(casey, name, 'School', await person(casey.api, `Rosa Diaz${RUN}d`));
            const before = await membersOf(orgApi, club.groupId);
            // When the coordinator adds Leo, born 15 years ago, as a minor and saves
            const view = await consoleAs(page, org, GROUPS);
            await openGroup(view, name);
            const main = page.getByRole('main');
            await addNew(main, 'Leo', `Rivera ${RUN}d`, yearsAgo(15), 'Minor');
            // Then the step shows the message for "PW_Error_Grp_Minor_Needs_Guardian" in plain words
            await expect(main.locator('.pw-notice')).toContainText(errorLabel('PW_Error_Grp_Minor_Needs_Guardian'), {
                timeout: 30_000
            });
            // And Leo is not added to the group
            await expect(main.getByRole('rowheader', { name: `Leo Rivera ${RUN}d` })).toHaveCount(0);
            expect((await membersOf(orgApi, club.groupId)).map((row) => row.Id)).toEqual(before.map((row) => row.Id));
        }
    );

    test('The groups screen works by keyboard alone @card:GRP-004', { tag: '@ui' }, async ({ page, org, orgApi }) => {
        // Tags: @card:GRP-004 @ui @a11y
        // Given a coordinator in the Console with 200 Volunteer Groups made by the factory
        const have = await count(orgApi, 'SELECT Id FROM PW_Volunteer_Group__c');
        if (have < 200) {
            await createMany(
                orgApi,
                'PW_Volunteer_Group__c',
                Array.from({ length: 200 - have }, (_, i) => ({
                    Name: `Factory Group ${RUN} ${String(i).padStart(3, '0')}`,
                    PW_Group_Type__c: 'Other'
                }))
            );
        }
        await consoleAs(page, org, GROUPS);
        const main = page.getByRole('main');
        await expect(main.locator('table[aria-busy]')).toHaveCount(0, { timeout: 30_000 });
        // And the list of 200 groups is paged and sortable
        const caption = (await main.locator('caption').first().innerText()).trim();
        const listed = Number(labelPattern('groups.list.caption').exec(caption)?.[1]?.replace(/\D/g, ''));
        expect(listed, `"${caption}" counts the groups`).toBeGreaterThanOrEqual(200);
        await expect(main.locator('tbody tr')).toHaveCount(25);
        // Then every control is reached with Tab and shows a visible focus ring
        await page.locator('body').focus();
        const next = main.getByRole('button', { name: label('groups.list.next'), exact: true });
        const reached = await tabTo(page, next, 'the Next page button');
        expect(reached).toContain(label('groups.list.new'));
        expect(reached.filter((name) => name.startsWith(label('groups.list.openFor', { name: '' })))).toHaveLength(25);
        await page.keyboard.press('Enter');
        await expect(main).toContainText(label('groups.list.page', { page: 2, pages: Math.ceil(listed / 25) }));
        const sort = main.getByLabel(label('groups.list.sort'));
        await page.keyboard.press('Shift+Tab');
        await tabTo(page, sort, 'the Sort by field').catch(async () => {
            // Sort by comes before the table, so reach it from the top again.
            await page.locator('body').focus();
            await tabTo(page, sort, 'the Sort by field');
        });
        await page.keyboard.type(label('groups.list.sort.largest'));
        await expect(sort).toHaveValue('Largest');
        await expect(main.locator('table[aria-busy]')).toHaveCount(0, { timeout: 30_000 });
        const people = (await main.locator('tbody tr td:nth-of-type(3)').allInnerTexts()).map((text) =>
            Number(text.replace(/\D/g, ''))
        );
        expect(people).toEqual([...people].sort((a, b) => b - a));
        // And axe finds no WCAG 2.1 AA violations
        expect(await axeViolations(page), 'axe on the Groups list').toEqual([]);
        // When the coordinator creates a group using only the keyboard
        await page.locator('body').focus();
        await tabTo(page, main.getByRole('link', { name: label('groups.list.new') }).first(), 'New group');
        await page.keyboard.press('Enter');
        const first = await waitForStep(page);
        expect(first === DONE ? DONE : first.id).toBe('details');
        expect(await axeViolations(page), 'axe on the New group wizard').toEqual([]);
        const name = `Keyboard Group ${RUN}`;
        const visited = await runKeyboardOnly(page, {
            details: { groupName: name },
            members: { memberWay: 'new', firstName: 'Kim', lastName: `Keys ${RUN}` }
        });
        expect(visited).toEqual(['details', 'members', REVIEW]);
        await expect(page.locator('[data-pw-wizard-done]')).toContainText(
            label('groups.wizard.done', { name, count: 1 })
        );
        await groupByName(orgApi, name);
    });
});

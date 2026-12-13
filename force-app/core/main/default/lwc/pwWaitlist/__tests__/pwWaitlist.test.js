import { createElement } from 'lwc';
import { readFileSync } from 'fs';
import { join } from 'path';
import PwWaitlist from 'c/pwWaitlist';
import listWaitlist from '@salesforce/apex/PW_WaitlistController.listWaitlist';
import promoteManually from '@salesforce/apex/PW_WaitlistController.promoteManually';
import { refreshApex } from '@salesforce/apex';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import notFound from '@salesforce/label/c.PW_Error_Not_Found';
import validation from '@salesforce/label/c.PW_Error_Validation';
import notWaitlisted from '@salesforce/label/c.PW_Error_Wtl_Not_Waitlisted';
import shiftFull from '@salesforce/label/c.PW_Error_Asg_Shift_Full';
import unexpected from '@salesforce/label/c.PW_Error_Unexpected';
import fixtures from '../../../uiBundles/PW_Console/src/api/mocks/fixtures.json';

jest.mock(
    '@salesforce/apex/PW_WaitlistController.listWaitlist',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/PW_WaitlistController.promoteManually', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex', () => ({ refreshApex: jest.fn(() => Promise.resolve()) }), { virtual: true });
jest.mock('lightning/uiRecordApi', () => ({ notifyRecordUpdateAvailable: jest.fn(() => Promise.resolve()) }));
jest.mock('@salesforce/label/c.PW_Waitlist_Card_Position', () => ({ default: 'No. {0}' }), { virtual: true });
jest.mock('@salesforce/label/c.PW_Waitlist_Card_Promoted', () => ({ default: '{0} got the spot.' }), {
    virtual: true
});
jest.mock('@salesforce/label/c.PW_Waitlist_Card_Skipped', () => ({ default: '{0} could not get the spot.' }), {
    virtual: true
});
jest.mock('@salesforce/label/c.PW_Waitlist_Card_Page', () => ({ default: 'Page {0} of {1}' }), { virtual: true });

const SHIFT_ID = fixtures.samples.PromotionResult.shiftId;
const SAMPLE = fixtures.samples.WaitlistEntry;

/** Waitlist entries built from the shared fixture, one per name, at positions 1, 2, 3... */
function entries(names) {
    return names.map((name, index) => ({
        ...SAMPLE,
        assignmentId: `${SAMPLE.assignmentId.slice(0, 15)}${String(index).padStart(3, '0')}`,
        contactName: name,
        position: index + 1
    }));
}

function manyNames(count) {
    return Array.from({ length: count }, (unused, index) => `Person ${index + 1}`);
}

function mount(props = {}) {
    const element = createElement('c-pw-waitlist', { is: PwWaitlist });
    Object.assign(element, { recordId: SHIFT_ID, ...props });
    document.body.appendChild(element);
    return element;
}

function all(element, id) {
    return [...element.shadowRoot.querySelectorAll(`[data-id="${id}"]`)];
}

function one(element, id) {
    return element.shadowRoot.querySelector(`[data-id="${id}"]`);
}

function texts(element, id) {
    return all(element, id).map((node) => node.textContent);
}

async function settle() {
    for (let i = 0; i < 5; i += 1) {
        // Let the promise chain and the re-render finish.
        await Promise.resolve();
    }
}

function promoteButton(element, name) {
    const row = all(element, 'row').find((node) => node.querySelector('[data-id="name"]').textContent === name);
    return row.querySelector('[data-id="promote"]');
}

function apexError(message) {
    return { body: { message }, status: 400 };
}

describe('c-pw-waitlist', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('renders from the shared fixtures through the mocked listWaitlist', async () => {
        const element = mount();
        listWaitlist.emit(fixtures.answers['Waitlist.listWaitlist']);
        await settle();

        expect(listWaitlist.getLastConfig()).toEqual({ shiftId: SHIFT_ID });
        expect(texts(element, 'name')).toEqual([SAMPLE.contactName]);
        expect(texts(element, 'position')).toEqual([`No. ${SAMPLE.position}`]);
    });

    it('shows the waitlist in order, each person with their position', async () => {
        const element = mount();
        const line = entries(['Ana Ruiz', 'Ben Cole', 'Cara Diaz']);
        listWaitlist.emit([line[2], line[0], line[1]]);
        await settle();

        expect(texts(element, 'name')).toEqual(['Ana Ruiz', 'Ben Cole', 'Cara Diaz']);
        expect(texts(element, 'position')).toEqual(['No. 1', 'No. 2', 'No. 3']);
        expect(one(element, 'empty')).toBeNull();
    });

    it('says in words, not color, whether a person can still take the shift', async () => {
        const element = mount();
        const line = entries(['Ana Ruiz', 'Ben Cole']);
        line[1].stillEligible = false;
        listWaitlist.emit(line);
        await settle();

        expect(texts(element, 'status')).toEqual(['c.PW_Waitlist_Card_Eligible', 'c.PW_Waitlist_Card_Not_Eligible']);
    });

    it('says nobody is waiting and shows no Promote button on an empty waitlist', async () => {
        const element = mount();
        listWaitlist.emit([]);
        await settle();

        expect(one(element, 'empty').textContent).toBe('c.PW_Waitlist_Card_Empty');
        expect(all(element, 'promote')).toHaveLength(0);
    });

    it('promotes a person through promoteManually, says so, and refreshes the card and the record', async () => {
        const element = mount();
        const line = entries(['Ana Ruiz', 'Ben Cole']);
        listWaitlist.emit(line);
        await settle();
        promoteManually.mockResolvedValue([
            {
                ...fixtures.samples.PromotionResult,
                promotedAssignmentIds: [line[1].assignmentId],
                skippedAssignmentIds: []
            }
        ]);

        promoteButton(element, 'Ben Cole').click();
        await settle();

        expect(promoteManually).toHaveBeenCalledWith({ assignmentIds: [line[1].assignmentId] });
        expect(one(element, 'notice').textContent).toBe('Ben Cole got the spot.');
        expect(refreshApex).toHaveBeenCalledTimes(1);
        expect(notifyRecordUpdateAvailable).toHaveBeenCalledWith([{ recordId: SHIFT_ID }]);

        listWaitlist.emit([line[0]]);
        await settle();
        expect(texts(element, 'name')).toEqual(['Ana Ruiz']);
    });

    it('says when promote skipped the person', async () => {
        const element = mount();
        const line = entries(['Ana Ruiz']);
        listWaitlist.emit(line);
        await settle();
        promoteManually.mockResolvedValue([
            {
                ...fixtures.samples.PromotionResult,
                promotedAssignmentIds: [],
                skippedAssignmentIds: [line[0].assignmentId]
            }
        ]);

        promoteButton(element, 'Ana Ruiz').click();
        await settle();

        expect(one(element, 'notice').textContent).toBe('Ana Ruiz could not get the spot.');
    });

    it('shows the PW_Error_Not_Found message when listWaitlist fails with it', async () => {
        const element = mount();
        listWaitlist.error(apexError(notFound).body, 404);
        await settle();

        expect(one(element, 'error').textContent).toBe(notFound);
        expect(all(element, 'row')).toHaveLength(0);
        expect(one(element, 'empty')).toBeNull();
    });

    it.each([
        ['PW_Error_Validation', validation],
        ['PW_Error_Wtl_Not_Waitlisted', notWaitlisted],
        ['PW_Error_Asg_Shift_Full', shiftFull]
    ])('shows the %s message on the card when promoteManually fails with it', async (key, message) => {
        const element = mount();
        listWaitlist.emit(entries(['Ana Ruiz']));
        await settle();
        promoteManually.mockRejectedValue(apexError(message));

        promoteButton(element, 'Ana Ruiz').click();
        await settle();

        expect(one(element, 'error').textContent).toBe(message);
        expect(one(element, 'notice')).toBeNull();
        expect(texts(element, 'name')).toEqual(['Ana Ruiz']);
    });

    it('shows the unexpected-error words when the error has no message', async () => {
        const element = mount();
        listWaitlist.emit(entries(['Ana Ruiz']));
        await settle();
        promoteManually.mockRejectedValue(new Error('network'));

        promoteButton(element, 'Ana Ruiz').click();
        await settle();

        expect(one(element, 'error').textContent).toBe(unexpected);
    });

    it('pages a list of 200 rows from listWaitlist', async () => {
        const element = mount();
        listWaitlist.emit(entries(manyNames(200)));
        await settle();

        expect(all(element, 'row')).toHaveLength(10);
        expect(one(element, 'page').textContent).toBe('Page 1 of 20');
        expect(one(element, 'previous').disabled).toBe(true);

        one(element, 'next').click();
        await settle();
        expect(texts(element, 'name')[0]).toBe('Person 11');
        expect(one(element, 'page').textContent).toBe('Page 2 of 20');

        for (let i = 0; i < 25; i += 1) {
            one(element, 'next').click();
        }
        await settle();
        expect(texts(element, 'name')).toEqual(manyNames(200).slice(190));
        expect(one(element, 'next').disabled).toBe(true);

        one(element, 'previous').click();
        await settle();
        expect(one(element, 'page').textContent).toBe('Page 19 of 20');
    });

    it('takes the page size from its design property and keeps it in range', async () => {
        const element = mount({ pageSize: 25 });
        listWaitlist.emit(entries(manyNames(200)));
        await settle();
        expect(all(element, 'row')).toHaveLength(25);

        element.pageSize = 500;
        await settle();
        expect(all(element, 'row')).toHaveLength(50);

        element.pageSize = 0;
        await settle();
        expect(all(element, 'row')).toHaveLength(10);
    });

    it('stays on a real page when the list gets shorter', async () => {
        const element = mount();
        const line = entries(manyNames(11));
        listWaitlist.emit(line);
        await settle();
        one(element, 'next').click();
        await settle();

        listWaitlist.emit(line.slice(0, 10));
        await settle();
        expect(all(element, 'row')).toHaveLength(10);
        expect(one(element, 'page')).toBeNull();
    });

    it('links to the waitlist of this shift in the Console', async () => {
        const element = mount();
        listWaitlist.emit([]);
        await settle();

        const link = one(element, 'console-link');
        expect(link.getAttribute('href')).toBe(`/app/c__PW_Console#/shifts/waitlist?shift=${SHIFT_ID}`);
        expect(link.textContent).toBe('c.PW_Waitlist_Card_Open_In_Console');
    });

    it('hides the Console link when the design property says so', async () => {
        const element = mount({ hideConsoleLink: true });
        listWaitlist.emit([]);
        await settle();

        expect(one(element, 'console-link')).toBeNull();
    });

    it('takes every string from a custom label', async () => {
        const element = mount();
        listWaitlist.emit(entries(manyNames(11)));
        await settle();

        const button = all(element, 'promote')[0];
        expect(button.label).toBe('c.PW_Waitlist_Card_Promote');
        expect(button.title).toBe('c.PW_Waitlist_Card_Promote_Name');
        expect(one(element, 'list').getAttribute('aria-label')).toBe('c.PW_Waitlist_Card_List_Label');
        expect(one(element, 'previous').label).toBe('c.PW_Waitlist_Card_Previous');
        expect(one(element, 'next').label).toBe('c.PW_Waitlist_Card_Next');
        expect(element.shadowRoot.querySelector('lightning-card').title).toBe('c.PW_Waitlist_Card_Title');
    });

    it('shows a labeled spinner until the waitlist loads', async () => {
        const element = mount();
        await settle();

        expect(element.shadowRoot.querySelector('lightning-spinner').alternativeText).toBe(
            'c.PW_Waitlist_Card_Loading'
        );
        listWaitlist.emit([]);
        await settle();
        expect(element.shadowRoot.querySelector('lightning-spinner')).toBeNull();
    });

    it('works by keyboard: every control is a native button or link, with words and an icon', async () => {
        const element = mount();
        listWaitlist.emit(entries(manyNames(11)));
        await settle();

        const buttons = [...element.shadowRoot.querySelectorAll('lightning-button')];
        expect(buttons.length).toBeGreaterThan(0);
        for (const button of buttons) {
            expect(button.label).toBeTruthy();
            expect(button.iconName).toBeTruthy();
            expect(button.getAttribute('tabindex')).not.toBe('-1');
        }
        const link = one(element, 'console-link');
        expect(link.tagName).toBe('A');
        expect(link.querySelector('lightning-icon')).not.toBeNull();
        expect(element.shadowRoot.querySelectorAll('[tabindex="-1"]')).toHaveLength(0);
        await expect(element).toBeAccessible();
    });

    it('is exposed to App Builder on Shift record pages with design properties', () => {
        const meta = readFileSync(join(__dirname, '..', 'pwWaitlist.js-meta.xml'), 'utf8');

        expect(meta).toContain('<isExposed>true</isExposed>');
        expect(meta).toContain('<target>lightning__RecordPage</target>');
        expect(meta).toContain('<object>PW_Shift__c</object>');
        expect(meta).toMatch(/<property[^>]+name="pageSize"/);
        expect(meta).toMatch(/<property[^>]+name="hideConsoleLink"/);
    });
});

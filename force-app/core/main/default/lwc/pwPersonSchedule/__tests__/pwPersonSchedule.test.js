import { createElement } from 'lwc';
import listPersonSchedule from '@salesforce/apex/PW_AssignmentController.listPersonSchedule';
import PwPersonSchedule from 'c/pwPersonSchedule';
import fixtures from '../../../uiBundles/PW_Console/src/api/mocks/fixtures.json';

jest.mock(
    '@salesforce/apex/PW_AssignmentController.listPersonSchedule',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/label/c.PW_Person_Schedule_Attended', () => ({ default: 'Attended, {0} hours' }), {
    virtual: true
});
jest.mock('@salesforce/label/c.PW_Person_Schedule_Page_Status', () => ({ default: 'Page {0} of {1}' }), {
    virtual: true
});

const CONTACT_ID = '003PW0000000000001';
const DAY = 24 * 60 * 60 * 1000;

function shift(name, daysFromNow, overrides = {}) {
    const startsAt = new Date(Date.now() + daysFromNow * DAY);
    return {
        ...fixtures.samples.AssignmentView,
        assignmentId: `a0APW${name.replace(/\W/g, '').padStart(13, '0').slice(-13)}`,
        contactId: CONTACT_ID,
        roleName: name,
        status: 'Confirmed',
        hours: null,
        startsAt: startsAt.toISOString(),
        endsAt: new Date(startsAt.getTime() + 3 * 60 * 60 * 1000).toISOString(),
        ...overrides
    };
}

async function settle() {
    for (let i = 0; i < 4; i += 1) {
        // Lets the wire and re-renders finish.
        await Promise.resolve();
    }
}

function mount(props = {}) {
    const element = createElement('c-pw-person-schedule', { is: PwPersonSchedule });
    Object.assign(element, { recordId: CONTACT_ID, ...props });
    document.body.appendChild(element);
    return element;
}

function rows(element) {
    return [...element.shadowRoot.querySelectorAll('tbody tr')].map((row) => ({
        shift: row.querySelector('th').textContent,
        status: row.querySelector('span').textContent,
        icon: row.querySelector('lightning-icon')?.iconName ?? null
    }));
}

function button(element, label) {
    return [...element.shadowRoot.querySelectorAll('lightning-button')].find((node) => node.label === label);
}

describe('c-pw-person-schedule', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('renders from mocked Apex with data from the shared fixtures, upcoming first', async () => {
        const element = mount();
        expect(element.shadowRoot.querySelector('[role="status"]').textContent).toBe('c.PW_Person_Schedule_Loading');
        listPersonSchedule.emit([
            shift('Nine days', 9),
            shift('Done', -5, { status: 'Completed', hours: 3 }),
            shift('Two days', 2)
        ]);
        await settle();
        expect(rows(element).map((row) => row.shift)).toEqual(['Two days', 'Nine days']);
        const config = listPersonSchedule.getLastConfig();
        expect(config.contactId).toBe(CONTACT_ID);
        expect(config.range.startDate < config.range.endDate).toBe(true);
    });

    it('past shifts show attended or no-show, in words and with an icon', async () => {
        const element = mount();
        listPersonSchedule.emit([
            shift('Food Sort', -5, { status: 'Completed', hours: 3 }),
            shift('Coat Drive', -12, { status: 'No Show' }),
            shift('Two days', 2)
        ]);
        await settle();
        button(element, 'c.PW_Person_Schedule_Past').click();
        await settle();
        expect(rows(element)).toEqual([
            { shift: 'Food Sort', status: 'Attended, 3 hours', icon: 'utility:check' },
            { shift: 'Coat Drive', status: 'c.PW_Person_Schedule_No_Show', icon: 'utility:close' }
        ]);
        expect(button(element, 'c.PW_Person_Schedule_Past').getAttribute('aria-pressed')).toBe('true');
        button(element, 'c.PW_Person_Schedule_Upcoming').click();
        await settle();
        expect(rows(element).map((row) => row.shift)).toEqual(['Two days']);
    });

    it('a person with no shifts says so', async () => {
        const element = mount();
        listPersonSchedule.emit([]);
        await settle();
        expect(element.shadowRoot.textContent).toContain('c.PW_Person_Schedule_None');
        expect(element.shadowRoot.querySelector('table')).toBeNull();
    });

    it('says when one tab is empty', async () => {
        const element = mount();
        listPersonSchedule.emit([shift('Two days', 2)]);
        await settle();
        button(element, 'c.PW_Person_Schedule_Past').click();
        await settle();
        expect(element.shadowRoot.textContent).toContain('c.PW_Person_Schedule_None_Past');
        listPersonSchedule.emit([shift('Done', -2, { status: 'Completed', hours: 2 })]);
        button(element, 'c.PW_Person_Schedule_Upcoming').click();
        await settle();
        expect(element.shadowRoot.textContent).toContain('c.PW_Person_Schedule_None_Upcoming');
    });

    it('every string comes from a custom label, and App Builder sets the range and page size', async () => {
        const element = mount({ daysBack: 30, daysAhead: 7, pageSize: 5 });
        listPersonSchedule.emit([]);
        await settle();
        expect(element.shadowRoot.querySelector('lightning-card').title).toBe('c.PW_Person_Schedule_Title');
        const { range } = listPersonSchedule.getLastConfig();
        const days = (Date.parse(range.endDate) - Date.parse(range.startDate)) / DAY;
        expect(days).toBe(37);
        expect(element.pageSize).toBe(5);
    });

    it('the Open in Console link opens the person schedule screen', () => {
        const element = mount();
        const link = element.shadowRoot.querySelector('a');
        expect(link.getAttribute('href')).toBe(`/app/c__PW_Console#/people/${CONTACT_ID}/schedule`);
        expect(link.textContent).toBe('c.PW_Person_Schedule_Open_In_Console');
    });

    it('a list of 200 rows from listPersonSchedule renders and pages', async () => {
        const element = mount({ pageSize: 'not a number' });
        listPersonSchedule.emit(Array.from({ length: 200 }, (_, index) => shift(`Shift ${index + 1}`, index + 1)));
        await settle();
        expect(rows(element)).toHaveLength(10);
        expect(element.shadowRoot.textContent).toContain('Page 1 of 20');
        expect(button(element, 'c.PW_Person_Schedule_Previous').disabled).toBe(true);
        button(element, 'c.PW_Person_Schedule_Next').click();
        await settle();
        expect(rows(element)[0].shift).toBe('Shift 11');
        for (let page = 2; page < 20; page += 1) {
            button(element, 'c.PW_Person_Schedule_Next').click();
            await settle();
        }
        expect(rows(element)[9].shift).toBe('Shift 200');
        expect(button(element, 'c.PW_Person_Schedule_Next').disabled).toBe(true);
        button(element, 'c.PW_Person_Schedule_Previous').click();
        await settle();
        expect(element.shadowRoot.textContent).toContain('Page 19 of 20');
    });

    for (const [labelKey, message] of [
        ['PW_Error_Not_Found', 'We could not find that. It may have been removed.'],
        ['PW_Error_Validation', 'Something needs a fix.']
    ]) {
        it(`shows the ${labelKey} message when the Apex call fails with it`, async () => {
            const element = mount();
            listPersonSchedule.error({ message });
            await settle();
            expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toBe(message);
        });
    }

    it('shows the unexpected-error label for a failure with no message', async () => {
        const element = mount();
        listPersonSchedule.error({ message: '' });
        await settle();
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toBe('c.PW_Error_Unexpected');
    });

    it('passes the accessibility check with keyboard-reachable controls', async () => {
        const element = mount();
        listPersonSchedule.emit([shift('Two days', 2), shift('Done', -3, { status: 'No Show' })]);
        await settle();
        await expect(element).toBeAccessible();
        const link = element.shadowRoot.querySelector('a');
        link.focus();
        expect(element.shadowRoot.activeElement).toBe(link);
    });
});

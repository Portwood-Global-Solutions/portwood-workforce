import { createElement } from 'lwc';
import { readFileSync } from 'fs';
import { join } from 'path';
import * as recordApi from 'lightning/uiRecordApi';
import listShiftRoster from '@salesforce/apex/PW_AssignmentController.listShiftRoster';
import assignPeople from '@salesforce/apex/PW_AssignmentController.assignPeople';
import cancelAssignments from '@salesforce/apex/PW_AssignmentController.cancelAssignments';
import PwShiftRoster from 'c/pwShiftRoster';
import fixtures from '../../../uiBundles/PW_Console/src/api/mocks/fixtures.json';

jest.mock(
    '@salesforce/apex/PW_AssignmentController.listShiftRoster',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/PW_AssignmentController.assignPeople', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/PW_AssignmentController.cancelAssignments', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/label/c.PW_Shift_Roster_Spots_Left', () => ({ default: '{0} of {1} spots left' }), {
    virtual: true
});
jest.mock('@salesforce/label/c.PW_Shift_Roster_Page_Status', () => ({ default: 'Page {0} of {1}' }), {
    virtual: true
});
jest.mock('@salesforce/label/c.PW_Shift_Roster_Cancel_For', () => ({ default: 'Cancel {0}' }), {
    virtual: true
});

const SHIFT_ID = 'a0SPW0000000000001';

function person(index, overrides = {}) {
    return {
        ...fixtures.samples.AssignmentView,
        assignmentId: `a0APW${String(index).padStart(13, '0')}`,
        shiftId: SHIFT_ID,
        contactName: `Person ${index + 1}`,
        status: 'Confirmed',
        ...overrides
    };
}

function result(overrides = {}) {
    return { ...fixtures.samples.AssignmentResult, reasons: [], ...overrides };
}

const SHIFT_RECORD = {
    fields: { PW_Capacity__c: { value: 5 }, PW_Open_Spots__c: { value: 3 } }
};

async function settle() {
    for (let i = 0; i < 5; i += 1) {
        // Lets promise chains and re-renders finish.
        await Promise.resolve();
    }
}

function mount(props = {}) {
    const element = createElement('c-pw-shift-roster', { is: PwShiftRoster });
    Object.assign(element, { recordId: SHIFT_ID, ...props });
    document.body.appendChild(element);
    return element;
}

function rowNames(element) {
    return [...element.shadowRoot.querySelectorAll('tbody th')].map((cell) => cell.textContent);
}

function button(element, label) {
    return [...element.shadowRoot.querySelectorAll('lightning-button')].find((node) => node.label === label);
}

describe('c-pw-shift-roster', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('renders from mocked Apex with data from the shared fixtures', async () => {
        const element = mount();
        expect(element.shadowRoot.querySelector('[role="status"]').textContent).toBe('c.PW_Shift_Roster_Loading');
        listShiftRoster.emit([person(0), person(1, { status: 'Waitlisted' }), person(2, { status: 'Completed' })]);
        recordApi.getRecord.emit(SHIFT_RECORD);
        await settle();
        expect(rowNames(element)).toEqual(['Person 1', 'Person 2', 'Person 3']);
        expect(element.shadowRoot.textContent).toContain('3 of 5 spots left');
        const cancels = [...element.shadowRoot.querySelectorAll('tbody lightning-button')];
        expect(cancels.map((node) => node.title)).toEqual(['Cancel Person 1', 'Cancel Person 2']);
        expect(listShiftRoster.getLastConfig()).toEqual({ shiftId: SHIFT_ID });
    });

    it('every string comes from a custom label, and App Builder sets the page size', async () => {
        const element = mount({ pageSize: 5 });
        listShiftRoster.emit([]);
        await settle();
        const card = element.shadowRoot.querySelector('lightning-card');
        expect(card.title).toBe('c.PW_Shift_Roster_Title');
        expect(element.shadowRoot.textContent).toContain('c.PW_Shift_Roster_Empty');
        expect(element.shadowRoot.querySelector('lightning-record-picker').label).toBe('c.PW_Shift_Roster_Add_Person');
        expect(element.pageSize).toBe(5);
    });

    it('the Open in Console link points at the shift roster screen', () => {
        const element = mount();
        const link = element.shadowRoot.querySelector('a');
        expect(link.getAttribute('href')).toBe(`/app/c__PW_Console#/shifts/roster?shift=${SHIFT_ID}`);
        expect(link.textContent).toBe('c.PW_Shift_Roster_Open_In_Console');
    });

    it('adds the picked person through assignPeople and reloads the roster', async () => {
        assignPeople.mockResolvedValue([result({ assignmentId: 'a0APW0000000000009', status: 'Confirmed' })]);
        const element = mount({ notifyPeople: true });
        listShiftRoster.emit([]);
        await settle();
        expect(button(element, 'c.PW_Shift_Roster_Add').disabled).toBe(true);
        element.shadowRoot
            .querySelector('lightning-record-picker')
            .dispatchEvent(new CustomEvent('change', { detail: { recordId: '003PW0000000000001' } }));
        await settle();
        button(element, 'c.PW_Shift_Roster_Add').click();
        await settle();
        expect(assignPeople).toHaveBeenCalledWith({
            request: { shiftId: SHIFT_ID, contactIds: ['003PW0000000000001'], notify: 'Email' }
        });
        expect(element.shadowRoot.querySelector('[role="status"]').textContent).toBe('c.PW_Shift_Roster_Added');
        expect(recordApi.notifyRecordUpdateAvailable).toHaveBeenCalledWith([{ recordId: SHIFT_ID }]);
    });

    it('says when the person went to the waitlist or cannot take the shift', async () => {
        const element = mount();
        listShiftRoster.emit([]);
        await settle();
        element.shadowRoot
            .querySelector('lightning-record-picker')
            .dispatchEvent(new CustomEvent('change', { detail: { recordId: '003PW0000000000001' } }));
        assignPeople.mockResolvedValueOnce([result({ assignmentId: 'a0APW0000000000009', status: 'Waitlisted' })]);
        await settle();
        button(element, 'c.PW_Shift_Roster_Add').click();
        await settle();
        expect(element.shadowRoot.textContent).toContain('c.PW_Shift_Roster_Waitlisted');
        assignPeople.mockResolvedValueOnce([result({ assignmentId: null, status: null })]);
        button(element, 'c.PW_Shift_Roster_Add').click();
        await settle();
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toBe('c.PW_Shift_Roster_Not_Placed');
        expect(assignPeople.mock.calls[0][0].request.notify).toBe('None');
    });

    it('cancels a person through cancelAssignments and opens the spot', async () => {
        cancelAssignments.mockResolvedValue([result({ status: 'Cancelled' })]);
        const element = mount();
        listShiftRoster.emit([person(0)]);
        await settle();
        element.shadowRoot.querySelector('tbody lightning-button').click();
        await settle();
        expect(cancelAssignments).toHaveBeenCalledWith({
            request: { assignmentIds: [person(0).assignmentId], notify: 'None' }
        });
        expect(element.shadowRoot.querySelector('[role="status"]').textContent).toBe('c.PW_Shift_Roster_Cancelled');
    });

    it('a list of 200 rows from listShiftRoster renders and pages', async () => {
        const element = mount();
        listShiftRoster.emit(Array.from({ length: 200 }, (_, index) => person(index)));
        await settle();
        expect(rowNames(element)).toHaveLength(20);
        expect(element.shadowRoot.textContent).toContain('Page 1 of 10');
        expect(button(element, 'c.PW_Shift_Roster_Previous').disabled).toBe(true);
        button(element, 'c.PW_Shift_Roster_Next').click();
        await settle();
        expect(rowNames(element)[0]).toBe('Person 21');
        for (let page = 2; page < 10; page += 1) {
            button(element, 'c.PW_Shift_Roster_Next').click();
            await settle();
        }
        expect(rowNames(element)[19]).toBe('Person 200');
        expect(button(element, 'c.PW_Shift_Roster_Next').disabled).toBe(true);
        button(element, 'c.PW_Shift_Roster_Previous').click();
        await settle();
        expect(element.shadowRoot.textContent).toContain('Page 9 of 10');
    });

    describe('shows the message an Apex call fails with', () => {
        const messages = {
            PW_Error_Not_Found: 'We could not find that. It may have been removed.',
            PW_Error_Validation: 'Something needs a fix.',
            PW_Error_Too_Many: 'That is too many at once.',
            PW_Error_Asg_Shift_Full: 'This shift is full.'
        };
        for (const [labelKey, message] of Object.entries(messages)) {
            it(`${labelKey} from assignPeople`, async () => {
                assignPeople.mockRejectedValue({ body: { message } });
                const element = mount();
                listShiftRoster.emit([]);
                await settle();
                element.shadowRoot
                    .querySelector('lightning-record-picker')
                    .dispatchEvent(new CustomEvent('change', { detail: { recordId: '003PW0000000000001' } }));
                await settle();
                button(element, 'c.PW_Shift_Roster_Add').click();
                await settle();
                expect(element.shadowRoot.querySelector('[role="alert"]').textContent.trim()).toBe(message);
            });
        }

        it('PW_Error_Not_Found from listShiftRoster', async () => {
            const element = mount();
            listShiftRoster.error({ message: messages.PW_Error_Not_Found });
            await settle();
            expect(element.shadowRoot.querySelector('[role="alert"]').textContent.trim()).toBe(
                messages.PW_Error_Not_Found
            );
        });

        it('a failure with no message as the unexpected-error label', async () => {
            cancelAssignments.mockRejectedValue(new Error('offline'));
            const element = mount();
            listShiftRoster.emit([person(0)]);
            await settle();
            element.shadowRoot.querySelector('tbody lightning-button').click();
            await settle();
            expect(element.shadowRoot.querySelector('[role="alert"]').textContent.trim()).toBe('c.PW_Error_Unexpected');
        });
    });

    it('passes the accessibility check with keyboard-reachable controls', async () => {
        const element = mount();
        listShiftRoster.emit([person(0)]);
        recordApi.getRecord.emit(SHIFT_RECORD);
        await settle();
        await expect(element).toBeAccessible();
        const link = element.shadowRoot.querySelector('a');
        link.focus();
        expect(element.shadowRoot.activeElement).toBe(link);
    });
});

describe('PW_Shift_Record_Page', () => {
    it('puts the roster under the shift details', () => {
        const xml = readFileSync(
            join(__dirname, '../../../flexipages/PW_Shift_Record_Page.flexipage-meta.xml'),
            'utf8'
        );
        const page = new DOMParser().parseFromString(xml, 'application/xml');
        const main = [...page.querySelectorAll('flexiPageRegions')].find(
            (region) => region.querySelector(':scope > name').textContent === 'main'
        );
        const components = [...main.querySelectorAll('componentName')].map((node) => node.textContent);
        expect(components).toEqual(['force:detailPanel', 'pwShiftRoster']);
    });
});

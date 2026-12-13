import { createElement } from 'lwc';
import { readFileSync } from 'fs';
import { join } from 'path';
import * as navigation from 'lightning/navigation';
import { graphql } from 'lightning/graphql';
import { FlowNavigationFinishEventName, FlowNavigationNextEventName } from 'lightning/flowSupport';
import checkEligibility from '@salesforce/apex/PW_EligibilityController.checkEligibility';
import assignPeople from '@salesforce/apex/PW_AssignmentController.assignPeople';
import PwShiftPicker from 'c/pwShiftPicker';
import fixtures from '../../../uiBundles/PW_Console/src/api/mocks/fixtures.json';

jest.mock('@salesforce/apex/PW_EligibilityController.checkEligibility', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/PW_AssignmentController.assignPeople', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/label/c.PW_Assign_Flow_Page_Status', () => ({ default: 'Page {0} of {1}' }), {
    virtual: true
});
jest.mock('@salesforce/label/c.PW_Assign_Flow_Pick_For', () => ({ default: 'Pick {0}' }), { virtual: true });

const ANA = '003PW0000000000001';

function shift(index) {
    return {
        Id: `a0SPW${String(index).padStart(13, '0')}`,
        Name: { value: `Shift ${index + 1}` },
        PW_Start__c: { value: new Date(Date.UTC(2027, 0, 1 + index, 15)).toISOString() }
    };
}

function emitShifts(count) {
    graphql.emit({
        uiapi: { query: { PW_Shift__c: { edges: Array.from({ length: count }, (_, i) => ({ node: shift(i) })) } } }
    });
}

function answer(shiftId, reasons = []) {
    return {
        ...fixtures.samples.EligibilityResult,
        contactId: ANA,
        shiftId,
        eligible: reasons.length === 0,
        reasons: reasons.map((code) => ({ ...fixtures.samples.EligibilityReason, code, blocking: true }))
    };
}

/** Answers every shift asked: eligible, unless its id is in blocked. */
function answerAll(blocked = {}) {
    checkEligibility.mockImplementation(({ shiftIds }) =>
        Promise.resolve(shiftIds.map((id) => answer(id, blocked[id] ?? [])))
    );
}

async function settle() {
    for (let i = 0; i < 6; i += 1) {
        // Lets the Apex promises and re-renders finish.
        await Promise.resolve();
    }
}

/** Mounts the picker as the flow does from Ana's Contact quick action, with two open shifts. */
async function mount(props = {}, { fromContact = true, shifts = 2 } = {}) {
    const element = createElement('c-pw-shift-picker', { is: PwShiftPicker });
    Object.assign(element, { availableActions: ['NEXT'], ...props });
    document.body.appendChild(element);
    if (fromContact) {
        navigation.CurrentPageReference.emit({
            type: 'standard__recordPage',
            attributes: { objectApiName: 'Contact', recordId: ANA, actionName: 'view' }
        });
    }
    emitShifts(shifts);
    await settle();
    return element;
}

function rows(element) {
    return [...element.shadowRoot.querySelectorAll('tbody tr')].map((row) => ({
        name: row.querySelector('th').textContent,
        status: row.querySelectorAll('td')[1].textContent,
        button: row.querySelector('lightning-button')
    }));
}

function button(element, label) {
    return [...element.shadowRoot.querySelectorAll('lightning-button')].find((node) => node.label === label);
}

function alertText(element) {
    return element.shadowRoot.querySelector('[role="alert"]')?.textContent.trim();
}

describe('c-pw-shift-picker', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('renders from mocked Apex with data from the shared fixtures', async () => {
        answerAll({ [shift(1).Id]: ['MissingWaiver'] });
        const element = await mount();
        expect(checkEligibility).toHaveBeenCalledWith({ contactIds: [ANA], shiftIds: [shift(0).Id, shift(1).Id] });
        const [first, second] = rows(element);
        expect(first.status).toBe('c.PW_Assign_Flow_Eligible');
        expect(first.button.disabled).toBe(false);
        expect(second.status).toBe('c.PW_Assign_Flow_Reason_Missing_Waiver');
        expect(second.button.disabled).toBe(true);
        expect(first.button.title).toBe('Pick Shift 1');
    });

    it('the flow assigns an eligible person and moves on', async () => {
        answerAll();
        assignPeople.mockResolvedValue([
            { ...fixtures.samples.AssignmentResult, contactId: ANA, shiftId: shift(0).Id, status: 'Confirmed' }
        ]);
        const element = await mount();
        const moves = [];
        element.addEventListener(FlowNavigationNextEventName, () => moves.push('NEXT'));
        expect(element.validate()).toEqual({ isValid: false, errorMessage: 'c.PW_Assign_Flow_Need_Pick' });
        rows(element)[0].button.click();
        await settle();
        expect(rows(element)[0].button.label).toBe('c.PW_Assign_Flow_Picked');
        expect(rows(element)[0].button.getAttribute('aria-pressed')).toBe('true');
        expect(element.validate()).toEqual({ isValid: true });
        button(element, 'c.PW_Assign_Flow_Assign').click();
        await settle();
        expect(assignPeople).toHaveBeenCalledWith({
            request: { shiftId: shift(0).Id, contactIds: [ANA], notify: 'Email' }
        });
        expect(moves).toEqual(['NEXT']);
    });

    it('finishes the flow when Next is not offered', async () => {
        answerAll();
        assignPeople.mockResolvedValue([{ ...fixtures.samples.AssignmentResult, status: 'Confirmed' }]);
        const element = await mount({ availableActions: ['FINISH'] });
        const moves = [];
        element.addEventListener(FlowNavigationFinishEventName, () => moves.push('FINISH'));
        rows(element)[0].button.click();
        button(element, 'c.PW_Assign_Flow_Assign').click();
        await settle();
        expect(moves).toEqual(['FINISH']);
    });

    it('an ineligible person sees the reason in plain words and is not assigned', async () => {
        answerAll({ [shift(0).Id]: ['MissingWaiver', 'Overlap'], [shift(1).Id]: ['NotAKnownCode'] });
        const element = await mount();
        const [first, second] = rows(element);
        expect(first.status).toBe('c.PW_Assign_Flow_Reason_Missing_Waiver c.PW_Assign_Flow_Reason_Overlap');
        expect(second.status).toBe('c.PW_Assign_Flow_Reason_Custom_Rule');
        button(element, 'c.PW_Assign_Flow_Assign').click();
        await settle();
        expect(alertText(element)).toBe('c.PW_Assign_Flow_Need_Pick');
        expect(assignPeople).not.toHaveBeenCalled();
    });

    it('says so when the booking places no one', async () => {
        answerAll();
        assignPeople.mockResolvedValue([{ ...fixtures.samples.AssignmentResult, assignmentId: null }]);
        const element = await mount();
        const moves = [];
        element.addEventListener(FlowNavigationNextEventName, () => moves.push('NEXT'));
        rows(element)[0].button.click();
        button(element, 'c.PW_Assign_Flow_Assign').click();
        await settle();
        expect(alertText(element)).toBe('c.PW_Assign_Flow_Not_Placed');
        expect(moves).toEqual([]);
    });

    it('asks for the person when the flow does not start from a Contact', async () => {
        answerAll();
        const element = await mount({}, { fromContact: false });
        expect(checkEligibility).not.toHaveBeenCalled();
        expect(element.shadowRoot.querySelector('a')).toBeNull();
        element.shadowRoot
            .querySelector('lightning-record-picker')
            .dispatchEvent(new CustomEvent('change', { detail: { recordId: ANA } }));
        await settle();
        expect(checkEligibility).toHaveBeenCalledTimes(1);
        navigation.CurrentPageReference.emit({ type: 'standard__namedPage', attributes: { pageName: 'home' } });
        expect(element.shadowRoot.querySelector('lightning-record-picker').value).toBe(ANA);
    });

    it('every string comes from a custom label, and App Builder sets the page size', async () => {
        answerAll();
        const element = await mount({ pageSize: 5 }, { shifts: 0 });
        expect(element.shadowRoot.querySelector('h2').textContent).toBe('c.PW_Assign_Flow_Pick_Shift');
        expect(element.shadowRoot.querySelector('lightning-record-picker').label).toBe('c.PW_Assign_Flow_Person');
        expect(element.shadowRoot.textContent).toContain('c.PW_Assign_Flow_None');
        expect(element.pageSize).toBe(5);
    });

    it('the Open in Console link points at the person schedule screen', async () => {
        answerAll();
        const element = await mount();
        const link = element.shadowRoot.querySelector('a');
        expect(link.getAttribute('href')).toBe(`/app/c__PW_Console#/people/${ANA}/schedule`);
        expect(link.textContent).toBe('c.PW_Assign_Flow_Open_In_Console');
    });

    it('a list of 200 rows from checkEligibility renders and pages', async () => {
        answerAll();
        const element = await mount({ pageSize: 'x' }, { shifts: 200 });
        expect(rows(element)).toHaveLength(20);
        expect(checkEligibility.mock.calls[0][0].shiftIds).toHaveLength(20);
        expect(element.shadowRoot.textContent).toContain('Page 1 of 10');
        for (let page = 1; page < 10; page += 1) {
            button(element, 'c.PW_Assign_Flow_Next').click();
            await settle();
        }
        expect(rows(element)[19].name).toBe('Shift 200');
        expect(checkEligibility).toHaveBeenCalledTimes(10);
        expect(button(element, 'c.PW_Assign_Flow_Next').disabled).toBe(true);
        button(element, 'c.PW_Assign_Flow_Previous').click();
        await settle();
        expect(checkEligibility).toHaveBeenCalledTimes(10);
        expect(rows(element)[0].status).toBe('c.PW_Assign_Flow_Eligible');
    });

    for (const [labelKey, message] of [
        ['PW_Error_Validation', 'Something needs a fix.'],
        ['PW_Error_Too_Many', 'That is too many at once.'],
        ['PW_Error_Elg_Unknown_Shift', 'We could not find that shift.'],
        ['PW_Error_Elg_Rule_Failed', 'A custom check failed.']
    ]) {
        it(`shows the ${labelKey} message when the Apex call fails with it`, async () => {
            checkEligibility.mockRejectedValue({ body: { message } });
            const element = await mount();
            expect(alertText(element)).toBe(message);
            expect(element.validate().isValid).toBe(false);
        });
    }

    it('shows the plain message when assigning fails, and the unexpected-error label with none', async () => {
        answerAll();
        assignPeople.mockRejectedValueOnce({ body: { message: 'Something needs a fix.' } });
        assignPeople.mockRejectedValueOnce(new Error('offline'));
        const element = await mount();
        rows(element)[0].button.click();
        button(element, 'c.PW_Assign_Flow_Assign').click();
        await settle();
        expect(alertText(element)).toBe('Something needs a fix.');
        button(element, 'c.PW_Assign_Flow_Assign').click();
        await settle();
        expect(alertText(element)).toBe('c.PW_Error_Unexpected');
    });

    it('shows the open shifts query error in words', async () => {
        const element = createElement('c-pw-shift-picker', { is: PwShiftPicker });
        document.body.appendChild(element);
        graphql.emitErrors([{ message: 'The shifts could not load.' }]);
        await settle();
        expect(alertText(element)).toBe('The shifts could not load.');
        graphql.emitErrors([{}]);
        await settle();
        expect(alertText(element)).toBe('c.PW_Error_Unexpected');
    });

    it('passes the accessibility check with keyboard-reachable controls', async () => {
        answerAll();
        const element = await mount();
        await expect(element).toBeAccessible();
        const link = element.shadowRoot.querySelector('a');
        link.focus();
        expect(element.shadowRoot.activeElement).toBe(link);
    });
});

describe('PW_Assign_To_Shift', () => {
    const xml = readFileSync(join(__dirname, '../../../flows/PW_Assign_To_Shift.flow-meta.xml'), 'utf8');
    const flow = new DOMParser().parseFromString(xml, 'application/xml');
    const byName = (name) =>
        [...flow.documentElement.children].find((node) => node.querySelector(':scope > name')?.textContent === name);
    const nextOf = (node) => node.querySelector(':scope > connector > targetReference')?.textContent;

    it('reaches Finish with the required answers only', () => {
        const path = [];
        let name = flow.querySelector('start > connector > targetReference').textContent;
        while (name) {
            path.push(name);
            name = nextOf(byName(name));
        }
        expect(path).toEqual(['Pick_Shift', 'Done']);
        expect(byName('Done').querySelector('allowFinish').textContent).toBe('true');
        const picker = byName('Pick_Shift').querySelector('fields');
        expect(picker.querySelector('extensionName').textContent).toBe('c:pwShiftPicker');
        expect(picker.querySelector('isRequired').textContent).toBe('true');
        expect(byName('Pick_Shift').querySelector('showFooter').textContent).toBe('false');
        expect(xml).toContain('{!$Label.PW_Assign_Flow_Done}');
    });
});

describe('the Contact quick action and PW_Volunteer_Layout', () => {
    const read = (path) =>
        new DOMParser().parseFromString(readFileSync(join(__dirname, '../../..', path), 'utf8'), 'application/xml');

    it('the Assign to Shift action runs the flow from a Contact', () => {
        const action = read('quickActions/Contact.PW_Assign_To_Shift.quickAction-meta.xml');
        expect(action.querySelector('type').textContent).toBe('Flow');
        expect(action.querySelector('flowDefinition').textContent).toBe('PW_Assign_To_Shift');
    });

    it("the volunteer layout shows the action first, with the person's assignments", () => {
        const layout = read('layouts/Contact-PW_Volunteer_Layout.layout-meta.xml');
        const first = layout.querySelector('platformActionListItems');
        expect(first.querySelector('actionName').textContent).toBe('Contact.PW_Assign_To_Shift');
        expect(first.querySelector('actionType').textContent).toBe('QuickAction');
        expect(layout.querySelector('relatedLists > relatedList').textContent).toBe('PW_Assignment__c.PW_Contact__c');
    });

    it('the Shift record page shows the waitlist beside the details', () => {
        const page = read('flexipages/PW_Shift_Record_Page.flexipage-meta.xml');
        expect(page.querySelector('sobjectType').textContent).toBe('PW_Shift__c');
        expect(page.querySelector('FlexiPage > type').textContent).toBe('RecordPage');
        const components = [...page.querySelectorAll('componentName')].map((node) => node.textContent);
        expect(components).toEqual(expect.arrayContaining(['force:detailPanel', 'pwWaitlist']));
    });
});

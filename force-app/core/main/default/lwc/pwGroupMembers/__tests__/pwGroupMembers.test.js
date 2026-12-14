import { readFileSync } from 'fs';
import { join } from 'path';
import { createElement } from 'lwc';
import * as recordApi from 'lightning/uiRecordApi';
import addMembers from '@salesforce/apex/PW_GroupsController.addMembers';
import getGroup from '@salesforce/apex/PW_GroupsController.getGroup';
import getPartnerReport from '@salesforce/apex/PW_GroupsController.getPartnerReport';
import removeMembers from '@salesforce/apex/PW_GroupsController.removeMembers';
import PwGroupMembers, { yearOf } from 'c/pwGroupMembers';
import fixtures from '../../../uiBundles/PW_Console/src/api/mocks/fixtures.json';

jest.mock('@salesforce/apex/PW_GroupsController.addMembers', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/PW_GroupsController.getGroup', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/PW_GroupsController.removeMembers', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/label/c.PW_Group_Members_Take_Out_For', () => ({ default: 'Take {0} out of the group' }), {
    virtual: true
});
jest.mock('@salesforce/label/c.PW_Group_Members_Confirm_Title', () => ({ default: 'Take {0} out of the group?' }), {
    virtual: true
});
jest.mock('@salesforce/label/c.PW_Group_Members_Taken_Out', () => ({ default: '{0} is out of the group.' }), {
    virtual: true
});
jest.mock('@salesforce/apex/PW_GroupsController.getPartnerReport', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/label/c.PW_Group_Members_Pending', () => ({ default: 'Ready to add ({0})' }), {
    virtual: true
});
jest.mock('@salesforce/label/c.PW_Group_Members_Remove_For', () => ({ default: 'Remove {0}' }), { virtual: true });
jest.mock('@salesforce/label/c.PW_Group_Members_Save', () => ({ default: 'Save {0}' }), { virtual: true });
jest.mock('@salesforce/label/c.PW_Group_Members_Members', () => ({ default: 'In the group ({0})' }), {
    virtual: true
});
jest.mock('@salesforce/label/c.PW_Group_Members_Page_Status', () => ({ default: 'Page {0} of {1}' }), {
    virtual: true
});

const GROUP_ID = 'a0GPW0000000000001';
const ACCOUNT_ID = fixtures.samples.PartnerReportRow.accountId;
const ANA = '003PW0000000000001';
const BEN = '003PW0000000000002';

function member(index, overrides = {}) {
    return {
        ...fixtures.samples.GroupMemberView,
        memberId: `a0MPW${String(index).padStart(13, '0')}`,
        contactId: `003PW${String(index).padStart(13, '0')}`,
        name: `Person ${index + 1}`,
        role: 'Member',
        minor: false,
        waiverCurrent: true,
        ...overrides
    };
}

/** The group's members as the server has them; getGroup lists them and a save adds to them. */
let server = [];

/** addMembers answers with these members and the server keeps them, as Groups.addMembers does. */
function answerSave(answer) {
    addMembers.mockImplementation(async () => {
        const byContact = new Map(server.map((row) => [row.contactId, row]));
        answer.forEach((row) => byContact.set(row.contactId, row));
        server = [...byContact.values()];
        return answer;
    });
}

async function settle() {
    for (let i = 0; i < 10; i += 1) {
        // Lets promise chains and re-renders finish.
        await Promise.resolve();
    }
}

function mount(props = {}) {
    const element = createElement('c-pw-group-members', { is: PwGroupMembers });
    Object.assign(element, { recordId: GROUP_ID, objectApiName: 'PW_Volunteer_Group__c', ...props });
    document.body.appendChild(element);
    return element;
}

function button(element, label) {
    return [...element.shadowRoot.querySelectorAll('lightning-button')].find((node) => node.label === label);
}

function rowNames(element) {
    return [...element.shadowRoot.querySelectorAll('tbody th')].map((cell) => cell.textContent);
}

async function pick(element, contactId, name, role = 'Member') {
    element.shadowRoot
        .querySelector('lightning-record-picker')
        .dispatchEvent(new CustomEvent('change', { detail: { recordId: contactId } }));
    await settle();
    recordApi.getRecord.emit({ fields: { Name: { value: name } } });
    element.shadowRoot
        .querySelector('lightning-combobox')
        .dispatchEvent(new CustomEvent('change', { detail: { value: role } }));
    await settle();
    button(element, 'c.PW_Group_Members_Add_To_List').click();
    await settle();
}

describe('c-pw-group-members', () => {
    beforeEach(() => {
        server = [];
        getGroup.mockImplementation(async () => ({
            details: { ...fixtures.samples.GroupView, groupId: GROUP_ID },
            members: [...server]
        }));
    });

    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('starts empty on a group, with the add controls and an Open in Console link', async () => {
        const element = mount();
        await settle();
        expect(element.shadowRoot.textContent).toContain('c.PW_Group_Members_Empty');
        expect(button(element, 'c.PW_Group_Members_Add_To_List').disabled).toBe(true);
        expect(element.shadowRoot.querySelector('a').getAttribute('href')).toBe('/app/c__PW_Console#/groups/team-days');
    });

    it('adds Ana and Ben to a group in one save', async () => {
        answerSave([
            member(1, { contactId: ANA, name: 'Ana Ruiz' }),
            member(2, { contactId: BEN, name: 'Ben Ortiz', role: 'Minor', minor: true, waiverCurrent: false })
        ]);
        const element = mount();
        await pick(element, ANA, 'Ana Ruiz');
        await pick(element, BEN, 'Ben Ortiz', 'Minor');
        expect(element.shadowRoot.querySelector('h3').textContent).toBe('Ready to add (2)');
        button(element, 'Save 2').click();
        await settle();
        expect(addMembers).toHaveBeenCalledWith({
            groupId: GROUP_ID,
            members: [
                { contactId: ANA, role: 'Member' },
                { contactId: BEN, role: 'Minor' }
            ]
        });
        expect(rowNames(element)).toEqual(['Ana Ruiz', 'Ben Ortiz']);
        expect(element.shadowRoot.querySelector('caption').textContent.trim()).toBe('In the group (2)');
        const cells = [...element.shadowRoot.querySelectorAll('tbody td:not(.pw-take-out)')].map((cell) =>
            cell.textContent.trim()
        );
        expect(cells).toEqual([
            'c.PW_Group_Members_Role_Member',
            'c.PW_Group_Members_Waiver_Current',
            'c.PW_Group_Members_Role_Minor',
            'c.PW_Group_Members_Waiver_Missing'
        ]);
        expect(element.shadowRoot.querySelector('[role="status"]').textContent).toBe('c.PW_Group_Members_Saved');
        expect(element.shadowRoot.querySelector('h3')).toBeNull();
    });

    it('sends addMembers exactly { groupId, members: [{ contactId, role }] } and nothing else', async () => {
        answerSave([member(1, { contactId: ANA, name: 'Ana Ruiz' })]);
        const element = mount();
        await pick(element, ANA, 'Ana Ruiz');
        button(element, 'Save 1').click();
        await settle();
        expect(addMembers).toHaveBeenCalledTimes(1);
        const [params] = addMembers.mock.calls[0];
        // PW_GroupMembersCardTest reads this same shape into PW_MemberInputDto, as Aura does.
        expect(JSON.stringify(params)).toBe(
            JSON.stringify({ groupId: GROUP_ID, members: [{ contactId: ANA, role: 'Member' }] })
        );
        expect(Object.keys(params.members[0])).toEqual(['contactId', 'role']);
        expect(typeof params.members[0].contactId).toBe('string');
    });

    describe('lists everyone in the group, before and after a save', () => {
        const MARIA = member(10, { name: 'Maria Rivera', role: 'Leader' });
        const LEO = member(11, { name: 'Leo Rivera', role: 'Minor', minor: true, waiverCurrent: false });

        it('lists Maria and Leo when the card opens, then Maria, Leo, and Ana after a save', async () => {
            server = [MARIA, LEO];
            answerSave([member(1, { contactId: ANA, name: 'Ana Ruiz' })]);
            const element = mount();
            await settle();
            expect(getGroup).toHaveBeenCalledWith({ groupId: GROUP_ID });
            expect(rowNames(element)).toEqual(['Maria Rivera', 'Leo Rivera']);
            expect(element.shadowRoot.textContent).not.toContain('c.PW_Group_Members_Empty');
            await pick(element, ANA, 'Ana Ruiz');
            button(element, 'Save 1').click();
            await settle();
            expect(getGroup).toHaveBeenCalledTimes(2);
            expect(rowNames(element)).toEqual(['Maria Rivera', 'Leo Rivera', 'Ana Ruiz']);
            expect(element.shadowRoot.querySelector('caption').textContent.trim()).toBe('In the group (3)');
        });

        it('lists what the server has after a save, not only the answer', async () => {
            server = [MARIA];
            answerSave([member(1, { contactId: ANA, name: 'Ana Ruiz' })]);
            const element = mount();
            await settle();
            server = [MARIA, LEO];
            await pick(element, ANA, 'Ana Ruiz');
            button(element, 'Save 1').click();
            await settle();
            expect(rowNames(element)).toEqual(['Maria Rivera', 'Leo Rivera', 'Ana Ruiz']);
        });

        it('says it is loading until getGroup answers, and only then that no one is in the group', async () => {
            let answer;
            getGroup.mockImplementation(
                () =>
                    new Promise((resolve) => {
                        answer = resolve;
                    })
            );
            const element = mount();
            await settle();
            expect(element.shadowRoot.textContent).toContain('c.PW_Group_Members_Loading');
            expect(element.shadowRoot.textContent).not.toContain('c.PW_Group_Members_Empty');
            answer({ details: fixtures.samples.GroupView, members: [] });
            await settle();
            expect(element.shadowRoot.textContent).not.toContain('c.PW_Group_Members_Loading');
            expect(element.shadowRoot.textContent).toContain('c.PW_Group_Members_Empty');
        });

        it('shows the message getGroup fails with', async () => {
            getGroup.mockRejectedValue({ body: { message: 'That group is gone.' } });
            const element = mount();
            await settle();
            expect(element.shadowRoot.querySelector('[role="alert"]').textContent.trim()).toBe('That group is gone.');
            expect(rowNames(element)).toEqual([]);
        });

        it('does not read a group on a company record', async () => {
            mount({ recordId: ACCOUNT_ID, objectApiName: 'Account' });
            await settle();
            expect(getGroup).not.toHaveBeenCalled();
        });
    });

    describe('takes a member out from the group record (GRP-015)', () => {
        const ANA_MEMBER = member(1, { contactId: ANA, name: 'Ana Ruiz' });
        const BEN_MEMBER = member(2, { contactId: BEN, name: 'Ben Cole' });

        /** removeMembers takes the asked members off the server, or answers each with a refusal. */
        function answerTakeOut(errorKey) {
            removeMembers.mockImplementation(async ({ memberIds }) => {
                if (!errorKey) {
                    server = server.filter((row) => !memberIds.includes(row.memberId));
                }
                return memberIds.map((recordId) => ({ recordId, success: !errorKey, errorKey }));
            });
        }

        function takeOutButton(element, name) {
            return [...element.shadowRoot.querySelectorAll('td.pw-take-out lightning-button')].find(
                (node) => node.title === `Take ${name} out of the group`
            );
        }

        function dialog(element) {
            return element.shadowRoot.querySelector('[role="alertdialog"]');
        }

        it('lists Ben only after Ana is taken out and the coordinator confirms', async () => {
            server = [ANA_MEMBER, BEN_MEMBER];
            answerTakeOut();
            const element = mount();
            await settle();
            expect(takeOutButton(element, 'Ana Ruiz').label).toBe('c.PW_Group_Members_Take_Out');
            takeOutButton(element, 'Ana Ruiz').click();
            await settle();
            expect(dialog(element).textContent).toContain('Take Ana Ruiz out of the group?');
            expect(removeMembers).not.toHaveBeenCalled();
            button(element, 'c.PW_Group_Members_Confirm_Yes').click();
            await settle();
            expect(removeMembers).toHaveBeenCalledWith({ memberIds: [ANA_MEMBER.memberId] });
            expect(getGroup).toHaveBeenCalledTimes(2);
            expect(dialog(element)).toBeNull();
            expect(rowNames(element)).toEqual(['Ben Cole']);
            expect(element.shadowRoot.querySelector('[role="status"]').textContent).toBe(
                'Ana Ruiz is out of the group.'
            );
        });

        it('keeps the member when the coordinator chooses Keep them or presses Escape', async () => {
            server = [ANA_MEMBER];
            const element = mount();
            await settle();
            takeOutButton(element, 'Ana Ruiz').click();
            await settle();
            button(element, 'c.PW_Group_Members_Confirm_No').click();
            await settle();
            expect(dialog(element)).toBeNull();
            takeOutButton(element, 'Ana Ruiz').click();
            await settle();
            dialog(element).dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
            await settle();
            expect(dialog(element)).toBeNull();
            expect(removeMembers).not.toHaveBeenCalled();
            expect(rowNames(element)).toEqual(['Ana Ruiz']);
        });

        it('opens the confirm box on Keep them and keeps Tab inside it', async () => {
            // jsdom does not move focus to custom elements, so record what the card focuses.
            let focused = null;
            const focus = jest.spyOn(HTMLElement.prototype, 'focus').mockImplementation(function record() {
                focused = this;
            });
            try {
                server = [ANA_MEMBER];
                const element = mount();
                await settle();
                takeOutButton(element, 'Ana Ruiz').click();
                await settle();
                const keep = button(element, 'c.PW_Group_Members_Confirm_No');
                const yes = button(element, 'c.PW_Group_Members_Confirm_Yes');
                expect(focused).toBe(keep);
                const tabFrom = (from, shiftKey) => {
                    const event = new KeyboardEvent('keydown', {
                        key: 'Tab',
                        shiftKey,
                        bubbles: true,
                        cancelable: true
                    });
                    from.dispatchEvent(event);
                    return event;
                };
                expect(tabFrom(keep, false).defaultPrevented).toBe(true);
                expect(focused).toBe(yes);
                tabFrom(yes, false);
                expect(focused).toBe(keep);
                tabFrom(keep, true);
                expect(focused).toBe(yes);
                await expect(element).toBeAccessible();
            } finally {
                focus.mockRestore();
            }
        });

        it('shows the guardian refusal beside the member it kept', async () => {
            server = [ANA_MEMBER, BEN_MEMBER];
            answerTakeOut('PW_Error_Grp_Minor_Needs_Guardian');
            const element = mount();
            await settle();
            takeOutButton(element, 'Ana Ruiz').click();
            await settle();
            button(element, 'c.PW_Group_Members_Confirm_Yes').click();
            await settle();
            expect(rowNames(element).map((name) => name.trim())).toEqual([
                expect.stringContaining('Ana Ruiz'),
                'Ben Cole'
            ]);
            const refusals = [...element.shadowRoot.querySelectorAll('.pw-refusal')];
            expect(refusals).toHaveLength(1);
            expect(refusals[0].closest('tr').querySelector('th').textContent).toContain('Ana Ruiz');
            expect(refusals[0].textContent.trim()).toBe('c.PW_Error_Grp_Minor_Needs_Guardian');
        });

        it('shows the message removeMembers fails with', async () => {
            server = [ANA_MEMBER];
            removeMembers.mockRejectedValue({ body: { message: 'Something needs a fix.' } });
            const element = mount();
            await settle();
            takeOutButton(element, 'Ana Ruiz').click();
            await settle();
            button(element, 'c.PW_Group_Members_Confirm_Yes').click();
            await settle();
            expect(element.shadowRoot.querySelector('[role="alert"]').textContent.trim()).toBe(
                'Something needs a fix.'
            );
            expect(rowNames(element)).toEqual(['Ana Ruiz']);
        });

        it('a group of 200 members renders and pages, each row with Take out', async () => {
            server = Array.from({ length: 200 }, (_, index) => member(index));
            const element = mount();
            await settle();
            expect(element.shadowRoot.querySelectorAll('td.pw-take-out lightning-button')).toHaveLength(10);
            button(element, 'c.PW_Group_Members_Next').click();
            await settle();
            const buttons = element.shadowRoot.querySelectorAll('td.pw-take-out lightning-button');
            expect(buttons).toHaveLength(10);
            expect(buttons[0].title).toBe('Take Person 11 out of the group');
        });
    });

    describe('starts each pick fresh after a save (GRP-016)', () => {
        function spyPicker(element) {
            const picker = element.shadowRoot.querySelector('lightning-record-picker');
            picker.clearSelection = jest.fn();
            picker.focus = jest.fn();
            return picker;
        }

        it('after a save that worked, the picker is cleared, Part is Member, and the pick list is empty', async () => {
            answerSave([member(1, { contactId: BEN, name: 'Ben Ortiz', role: 'Leader' })]);
            const element = mount();
            await settle();
            const picker = spyPicker(element);
            await pick(element, BEN, 'Ben Ortiz', 'Leader');
            button(element, 'Save 1').click();
            await settle();
            expect(picker.clearSelection).toHaveBeenCalledTimes(1);
            expect(picker.focus).toHaveBeenCalled();
            expect(element.shadowRoot.querySelector('lightning-combobox').value).toBe('Member');
            expect(element.shadowRoot.querySelectorAll('li')).toHaveLength(0);
            // The picker holds no one, so Add to list waits for the next person.
            expect(button(element, 'c.PW_Group_Members_Add_To_List').disabled).toBe(true);
            expect(rowNames(element)).toEqual(['Ben Ortiz']);
        });

        it('a save of 50 picks clears all of them and lists the group again once', async () => {
            const fifty = Array.from({ length: 50 }, (_, index) => member(index));
            answerSave(fifty);
            const element = mount();
            await settle();
            const picker = spyPicker(element);
            for (const row of fifty) {
                await pick(element, row.contactId, row.name);
            }
            getGroup.mockClear();
            button(element, 'Save 50').click();
            await settle();
            expect(addMembers.mock.calls[0][0].members).toHaveLength(50);
            expect(getGroup).toHaveBeenCalledTimes(1);
            expect(picker.clearSelection).toHaveBeenCalledTimes(1);
            expect(element.shadowRoot.querySelectorAll('li')).toHaveLength(0);
            expect(element.shadowRoot.querySelector('caption').textContent.trim()).toBe('In the group (50)');
        });

        it('after a save that failed, the picks stay and the error shows in plain words beside them', async () => {
            addMembers.mockRejectedValue({ body: { message: 'A minor needs a parent or guardian in the group.' } });
            const element = mount();
            await settle();
            const picker = spyPicker(element);
            await pick(element, BEN, 'Ben Ortiz', 'Minor');
            button(element, 'Save 1').click();
            await settle();
            expect(picker.clearSelection).not.toHaveBeenCalled();
            expect(element.shadowRoot.querySelector('lightning-combobox').value).toBe('Minor');
            expect(element.shadowRoot.querySelectorAll('li')).toHaveLength(1);
            expect(button(element, 'c.PW_Group_Members_Add_To_List').disabled).toBe(false);
            expect(element.shadowRoot.querySelector('[role="alert"]').textContent.trim()).toBe(
                'A minor needs a parent or guardian in the group.'
            );
        });

        it('shows the intro label, which names both Add to list and Take out in each language', async () => {
            const element = mount();
            await settle();
            expect(element.shadowRoot.querySelector('p').textContent).toBe('c.PW_Group_Members_Intro');
            // The label generator fails any English label above grade 6, so only the words are checked here.
            const catalog = readFileSync(
                join(__dirname, '../../../../../../../score/labels/group-members-card.yaml'),
                'utf8'
            );
            const intro = catalog.split('groupMembersCard.intro:')[1].split('\n\n')[0];
            expect(intro).toMatch(/en: '.*Add to list.*Take out.*'/);
            expect(intro).toMatch(/es: '.*Agregar a la lista.*Sacar.*'/);
        });
    });

    it('never lists a person twice', async () => {
        answerSave([member(1, { contactId: ANA, name: 'Ana Ruiz' })]);
        const element = mount();
        await pick(element, ANA, 'Ana Ruiz');
        await pick(element, ANA, 'Ana Ruiz', 'Leader');
        expect(element.shadowRoot.querySelectorAll('li')).toHaveLength(1);
        expect(element.shadowRoot.querySelector('li').textContent).toContain('c.PW_Group_Members_Role_Leader');
        button(element, 'Save 1').click();
        await settle();
        await pick(element, ANA, 'Ana Ruiz');
        button(element, 'Save 1').click();
        await settle();
        expect(rowNames(element)).toEqual(['Ana Ruiz']);
    });

    it('takes a person off the list before saving', async () => {
        const element = mount();
        await pick(element, ANA, 'Ana Ruiz');
        await pick(element, BEN, 'Ben Ortiz');
        const remove = button(element, 'c.PW_Group_Members_Remove');
        expect(remove.title).toBe('Remove Ana Ruiz');
        remove.click();
        await settle();
        expect(element.shadowRoot.querySelector('li').textContent).toContain('Ben Ortiz');
        expect(button(element, 'Save 1')).toBeTruthy();
    });

    describe('shows the message addMembers fails with, and keeps the list', () => {
        const messages = {
            PW_Error_Grp_Minor_Needs_Guardian: 'A minor needs a parent or guardian in the group.',
            PW_Error_Validation: 'Something needs a fix.'
        };
        for (const [labelKey, message] of Object.entries(messages)) {
            it(`${labelKey}`, async () => {
                addMembers.mockRejectedValue({ body: { message } });
                const element = mount();
                await pick(element, BEN, 'Ben Ortiz', 'Minor');
                button(element, 'Save 1').click();
                await settle();
                expect(element.shadowRoot.querySelector('[role="alert"]').textContent.trim()).toBe(message);
                expect(element.shadowRoot.querySelectorAll('li')).toHaveLength(1);
                expect(rowNames(element)).toEqual([]);
            });
        }

        it('a failure with no message as the unexpected-error label', async () => {
            addMembers.mockRejectedValue(new Error('offline'));
            const element = mount();
            await pick(element, ANA, 'Ana Ruiz');
            button(element, 'Save 1').click();
            await settle();
            expect(element.shadowRoot.querySelector('[role="alert"]').textContent.trim()).toBe('c.PW_Error_Unexpected');
        });
    });

    it('a list of 200 members from addMembers renders and pages', async () => {
        answerSave(Array.from({ length: 200 }, (_, index) => member(index)));
        const element = mount();
        await pick(element, ANA, 'Ana Ruiz');
        button(element, 'Save 1').click();
        await settle();
        expect(rowNames(element)).toHaveLength(10);
        expect(element.shadowRoot.textContent).toContain('Page 1 of 20');
        expect(button(element, 'c.PW_Group_Members_Previous').disabled).toBe(true);
        for (let page = 1; page < 20; page += 1) {
            button(element, 'c.PW_Group_Members_Next').click();
            await settle();
        }
        expect(element.shadowRoot.textContent).toContain('Page 20 of 20');
        expect(rowNames(element)[9]).toBe('Person 200');
        expect(button(element, 'c.PW_Group_Members_Next').disabled).toBe(true);
        button(element, 'c.PW_Group_Members_Previous').click();
        await settle();
        expect(element.shadowRoot.textContent).toContain('Page 19 of 20');
    });

    it('passes the accessibility check with 200 members and keyboard-reachable controls', async () => {
        answerSave(Array.from({ length: 200 }, (_, index) => member(index)));
        const element = mount({ pageSize: 25 });
        await pick(element, ANA, 'Ana Ruiz');
        button(element, 'Save 1').click();
        await settle();
        expect(rowNames(element)).toHaveLength(25);
        await expect(element).toBeAccessible();
        const link = element.shadowRoot.querySelector('a');
        link.focus();
        expect(element.shadowRoot.activeElement).toBe(link);
        expect(element.shadowRoot.querySelector('table caption')).toBeTruthy();
        expect(element.shadowRoot.querySelectorAll('thead th[scope="col"]')).toHaveLength(4);
    });

    describe('on a company Account', () => {
        it("shows only that company's partner hours for this year", async () => {
            getPartnerReport.mockResolvedValue([
                {
                    ...fixtures.samples.PartnerReportRow,
                    companyName: 'Acme Logistics',
                    volunteers: 3,
                    hours: 20,
                    matchingRate: 10,
                    matchingAmount: 200
                },
                { ...fixtures.samples.PartnerReportRow, accountId: '001PW0000000000009', companyName: 'Other' }
            ]);
            const element = mount({ recordId: ACCOUNT_ID, objectApiName: 'Account' });
            await settle();
            expect(element.shadowRoot.querySelector('lightning-record-picker')).toBeNull();
            expect(element.shadowRoot.querySelector('a').getAttribute('href')).toBe(
                '/app/c__PW_Console#/groups/partner-report'
            );
            button(element, 'c.PW_Group_Members_Partner_Button').click();
            await settle();
            expect(getPartnerReport).toHaveBeenCalledWith({ range: yearOf() });
            const values = [...element.shadowRoot.querySelectorAll('dd')].map((cell) => cell.textContent);
            expect(values).toEqual(['3', '20', '10.00', '200.00']);
            expect(element.shadowRoot.textContent).not.toContain('Other');
            await expect(element).toBeAccessible();
        });

        it('says so when the company has no partner hours', async () => {
            getPartnerReport.mockResolvedValue([]);
            const element = mount({ recordId: ACCOUNT_ID, objectApiName: 'Account' });
            button(element, 'c.PW_Group_Members_Partner_Button').click();
            await settle();
            expect(element.shadowRoot.querySelector('[role="status"]').textContent).toBe(
                'c.PW_Group_Members_Partner_None'
            );
        });

        it('shows the message getPartnerReport fails with', async () => {
            getPartnerReport.mockRejectedValue({ body: { message: 'Something needs a fix.' } });
            const element = mount({ recordId: ACCOUNT_ID, objectApiName: 'Account' });
            button(element, 'c.PW_Group_Members_Partner_Button').click();
            await settle();
            expect(element.shadowRoot.querySelector('[role="alert"]').textContent.trim()).toBe(
                'Something needs a fix.'
            );
        });
    });

    it('yearOf covers January 1 to December 31', () => {
        expect(yearOf(new Date(2027, 5, 15))).toEqual({ startDate: '2027-01-01', endDate: '2027-12-31' });
    });
});

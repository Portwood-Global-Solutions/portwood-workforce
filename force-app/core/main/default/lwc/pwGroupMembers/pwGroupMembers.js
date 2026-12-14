import { LightningElement, api, wire } from 'lwc';
import { getRecord, getFieldValue } from 'lightning/uiRecordApi';
import CONTACT_NAME from '@salesforce/schema/Contact.Name';
import addMembers from '@salesforce/apex/PW_GroupsController.addMembers';
import getGroup from '@salesforce/apex/PW_GroupsController.getGroup';
import getPartnerReport from '@salesforce/apex/PW_GroupsController.getPartnerReport';
import removeMembers from '@salesforce/apex/PW_GroupsController.removeMembers';
import title from '@salesforce/label/c.PW_Group_Members_Title';
import intro from '@salesforce/label/c.PW_Group_Members_Intro';
import person from '@salesforce/label/c.PW_Group_Members_Person';
import role from '@salesforce/label/c.PW_Group_Members_Role';
import roleMember from '@salesforce/label/c.PW_Group_Members_Role_Member';
import roleMinor from '@salesforce/label/c.PW_Group_Members_Role_Minor';
import roleLeader from '@salesforce/label/c.PW_Group_Members_Role_Leader';
import addToList from '@salesforce/label/c.PW_Group_Members_Add_To_List';
import pending from '@salesforce/label/c.PW_Group_Members_Pending';
import remove from '@salesforce/label/c.PW_Group_Members_Remove';
import removeFor from '@salesforce/label/c.PW_Group_Members_Remove_For';
import save from '@salesforce/label/c.PW_Group_Members_Save';
import saved from '@salesforce/label/c.PW_Group_Members_Saved';
import empty from '@salesforce/label/c.PW_Group_Members_Empty';
import members from '@salesforce/label/c.PW_Group_Members_Members';
import columnName from '@salesforce/label/c.PW_Group_Members_Column_Name';
import columnRole from '@salesforce/label/c.PW_Group_Members_Column_Role';
import columnWaiver from '@salesforce/label/c.PW_Group_Members_Column_Waiver';
import waiverCurrent from '@salesforce/label/c.PW_Group_Members_Waiver_Current';
import waiverMissing from '@salesforce/label/c.PW_Group_Members_Waiver_Missing';
import previous from '@salesforce/label/c.PW_Group_Members_Previous';
import next from '@salesforce/label/c.PW_Group_Members_Next';
import pageStatus from '@salesforce/label/c.PW_Group_Members_Page_Status';
import openInConsole from '@salesforce/label/c.PW_Group_Members_Open_In_Console';
import partnerTitle from '@salesforce/label/c.PW_Group_Members_Partner_Title';
import partnerIntro from '@salesforce/label/c.PW_Group_Members_Partner_Intro';
import partnerButton from '@salesforce/label/c.PW_Group_Members_Partner_Button';
import partnerPeople from '@salesforce/label/c.PW_Group_Members_Partner_People';
import partnerHours from '@salesforce/label/c.PW_Group_Members_Partner_Hours';
import partnerRate from '@salesforce/label/c.PW_Group_Members_Partner_Rate';
import partnerAmount from '@salesforce/label/c.PW_Group_Members_Partner_Amount';
import partnerNone from '@salesforce/label/c.PW_Group_Members_Partner_None';
import loading from '@salesforce/label/c.PW_Group_Members_Loading';
import unexpected from '@salesforce/label/c.PW_Error_Unexpected';
import columnTakeOut from '@salesforce/label/c.PW_Group_Members_Column_Take_Out';
import takeOut from '@salesforce/label/c.PW_Group_Members_Take_Out';
import takeOutFor from '@salesforce/label/c.PW_Group_Members_Take_Out_For';
import confirmTitle from '@salesforce/label/c.PW_Group_Members_Confirm_Title';
import confirmBody from '@salesforce/label/c.PW_Group_Members_Confirm_Body';
import confirmYes from '@salesforce/label/c.PW_Group_Members_Confirm_Yes';
import confirmNo from '@salesforce/label/c.PW_Group_Members_Confirm_No';
import takenOut from '@salesforce/label/c.PW_Group_Members_Taken_Out';
import needsGuardian from '@salesforce/label/c.PW_Error_Grp_Minor_Needs_Guardian';
import notFound from '@salesforce/label/c.PW_Error_Not_Found';
import validation from '@salesforce/label/c.PW_Error_Validation';

const ACCOUNT = 'Account';
const MAX_PER_SAVE = 100;

/** The plain-language message for each error key removeMembers answers a member with. */
const REFUSALS = {
    PW_Error_Grp_Minor_Needs_Guardian: needsGuardian,
    PW_Error_Not_Found: notFound,
    PW_Error_Validation: validation
};

/** Fills {0}, {1}, ... in a custom label. */
function fill(label, ...values) {
    return values.reduce((text, value, index) => text.replace(`{${index}}`, value), label);
}

/** The plain-language message an Apex call failed with. */
function messageOf(error) {
    const message = error?.body?.message;
    return typeof message === 'string' && message ? message : unexpected;
}

function isoDay(at) {
    const month = String(at.getMonth() + 1).padStart(2, '0');
    const day = String(at.getDate()).padStart(2, '0');
    return `${at.getFullYear()}-${month}-${day}`;
}

/** January 1 to December 31 of the year that holds the given day. */
export function yearOf(today = new Date()) {
    return {
        startDate: isoDay(new Date(today.getFullYear(), 0, 1)),
        endDate: isoDay(new Date(today.getFullYear(), 11, 31))
    };
}

/**
 * A group or company record page card. On a group: pick people, list them, and save them as
 * members. On a company Account: this year's partner hours and match amount.
 */
export default class PwGroupMembers extends LightningElement {
    /** The record Id the page gives the card. */
    @api recordId;
    /** The record's object, which the page gives the card. */
    @api objectApiName;
    /** Members on one page (App Builder design property). */
    @api pageSize = 10;

    labels = {
        title,
        intro,
        person,
        role,
        addToList,
        remove,
        empty,
        columnName,
        columnRole,
        columnWaiver,
        previous,
        next,
        openInConsole,
        partnerTitle,
        partnerIntro,
        partnerButton,
        partnerPeople,
        partnerHours,
        partnerRate,
        partnerAmount,
        partnerNone,
        loading,
        columnTakeOut,
        takeOut,
        confirmBody,
        confirmYes,
        confirmNo
    };

    roleOptions = [
        { label: roleMember, value: 'Member' },
        { label: roleMinor, value: 'Minor' },
        { label: roleLeader, value: 'Leader' }
    ];

    pickedId = null;
    pickedRole = 'Member';
    picks = [];
    members = [];
    pageNumber = 1;
    busy = false;
    notice = null;
    errorMessage = null;
    partner = undefined;
    /** True once the group's members have been read from Groups.getGroup (or that read failed). */
    membersLoaded = false;
    /** The member the confirm box asks about, or null when it is closed. */
    confirming = null;
    /** Why a member was kept back, by Group Member Id. */
    refusals = {};
    focusConfirm = false;

    @wire(getRecord, { recordId: '$pickedId', fields: [CONTACT_NAME] })
    picked;

    get pickedName() {
        return getFieldValue(this.picked?.data, CONTACT_NAME);
    }

    get isCompany() {
        return this.objectApiName === ACCOUNT;
    }

    get cardTitle() {
        return this.isCompany ? partnerTitle : title;
    }

    get consoleUrl() {
        return this.isCompany ? '/app/c__PW_Console#/groups/partner-report' : '/app/c__PW_Console#/groups/team-days';
    }

    get roleName() {
        return Object.fromEntries(this.roleOptions.map((option) => [option.value, option.label]));
    }

    get addDisabled() {
        return this.busy || !this.pickedId || !this.pickedName || this.picks.length >= MAX_PER_SAVE;
    }

    get hasPicks() {
        return this.picks.length > 0;
    }

    get pendingText() {
        return fill(pending, this.picks.length);
    }

    get shownPicks() {
        return this.picks.map((pick) => ({
            ...pick,
            roleLabel: this.roleName[pick.role],
            removeLabel: fill(removeFor, pick.name)
        }));
    }

    get saveLabel() {
        return fill(save, this.picks.length);
    }

    get saveDisabled() {
        return this.busy || this.picks.length === 0;
    }

    get hasMembers() {
        return this.members.length > 0;
    }

    get isEmpty() {
        return this.membersLoaded && !this.hasMembers && !this.hasPicks;
    }

    get membersLoading() {
        return !this.isCompany && !this.membersLoaded;
    }

    get membersCaption() {
        return fill(members, this.members.length);
    }

    get perPage() {
        const size = Number(this.pageSize);
        return Number.isInteger(size) && size > 0 ? size : 10;
    }

    get pageCount() {
        return Math.max(1, Math.ceil(this.members.length / this.perPage));
    }

    get shownMembers() {
        const page = Math.min(this.pageNumber, this.pageCount);
        return this.members.slice((page - 1) * this.perPage, page * this.perPage).map((member) => ({
            key: member.memberId,
            name: member.name,
            roleLabel: this.roleName[member.role] ?? member.role,
            waiver: member.waiverCurrent ? waiverCurrent : waiverMissing,
            waiverIcon: member.waiverCurrent ? 'utility:success' : 'utility:warning',
            takeOutLabel: fill(takeOutFor, member.name),
            refusal: this.refusals[member.memberId]
        }));
    }

    get hasPages() {
        return this.pageCount > 1;
    }

    get pageText() {
        return fill(pageStatus, Math.min(this.pageNumber, this.pageCount), this.pageCount);
    }

    get onFirstPage() {
        return this.pageNumber <= 1;
    }

    get onLastPage() {
        return this.pageNumber >= this.pageCount;
    }

    get confirmHeading() {
        return this.confirming ? fill(confirmTitle, this.confirming.name) : '';
    }

    get partnerLoaded() {
        return this.partner !== undefined;
    }

    get money() {
        return new Intl.NumberFormat(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 });
    }

    get partnerRow() {
        if (!this.partner) {
            return null;
        }
        return {
            company: this.partner.companyName,
            people: String(this.partner.volunteers),
            hours: String(this.partner.hours),
            rate: this.money.format(this.partner.matchingRate),
            amount: this.money.format(this.partner.matchingAmount)
        };
    }

    connectedCallback() {
        if (!this.isCompany && this.recordId) {
            this.loadMembers();
        }
    }

    /** Lists everyone in the group, from Groups.getGroup. */
    async loadMembers() {
        try {
            const detail = await getGroup({ groupId: this.recordId });
            this.members = detail?.members ?? [];
        } catch (error) {
            this.errorMessage = messageOf(error);
        } finally {
            this.membersLoaded = true;
        }
    }

    handlePerson(event) {
        this.pickedId = event.detail?.recordId ?? null;
    }

    handleRole(event) {
        this.pickedRole = event.detail.value;
    }

    handleAddToList() {
        const contactId = this.pickedId;
        const name = this.pickedName;
        if (!contactId || !name) {
            return;
        }
        this.picks = [
            ...this.picks.filter((pick) => pick.contactId !== contactId),
            { contactId, name, role: this.pickedRole }
        ];
        this.notice = null;
    }

    handleRemove(event) {
        const contactId = event.currentTarget.dataset.id;
        this.picks = this.picks.filter((pick) => pick.contactId !== contactId);
    }

    handleTakeOut(event) {
        const memberId = event.currentTarget.dataset.id;
        const member = this.members.find((row) => row.memberId === memberId);
        if (member) {
            this.confirming = { memberId, name: member.name };
            this.focusConfirm = true;
        }
    }

    renderedCallback() {
        if (this.focusConfirm) {
            this.focusConfirm = false;
            this.confirmButtons()[0]?.focus();
        }
    }

    confirmButtons() {
        return [...this.template.querySelectorAll('[data-confirm]')];
    }

    /** Keeps the keyboard inside the confirm box; Escape closes it. */
    handleConfirmKeydown(event) {
        if (event.key === 'Escape') {
            this.handleKeep();
            return;
        }
        if (event.key !== 'Tab') {
            return;
        }
        const buttons = this.confirmButtons();
        // The key comes from the focused button, so its place in the box says where Tab goes next.
        const at = buttons.indexOf(event.target);
        const nextAt = event.shiftKey ? at - 1 : at + 1;
        event.preventDefault();
        buttons[(nextAt + buttons.length) % buttons.length].focus();
    }

    handleKeep() {
        const memberId = this.confirming?.memberId;
        this.confirming = null;
        // Puts the keyboard back on the row's Take out button.
        Promise.resolve().then(() => {
            this.template.querySelector(`lightning-button[data-id="${memberId}"]`)?.focus();
        });
    }

    async handleConfirmTakeOut() {
        const { memberId, name } = this.confirming;
        this.confirming = null;
        this.busy = true;
        this.errorMessage = null;
        this.notice = null;
        try {
            const [result] = (await removeMembers({ memberIds: [memberId] })) ?? [];
            const refusals = { ...this.refusals };
            delete refusals[memberId];
            if (result?.success) {
                this.notice = fill(takenOut, name);
            } else {
                refusals[memberId] = REFUSALS[result?.errorKey] ?? unexpected;
            }
            this.refusals = refusals;
        } catch (error) {
            this.errorMessage = messageOf(error);
        }
        await this.loadMembers();
        this.busy = false;
    }

    handlePrevious() {
        this.pageNumber = Math.max(1, this.pageNumber - 1);
    }

    handleNext() {
        this.pageNumber = Math.min(this.pageCount, this.pageNumber + 1);
    }

    async handleSave() {
        this.busy = true;
        this.errorMessage = null;
        this.notice = null;
        try {
            const answer = await addMembers({
                groupId: this.recordId,
                members: this.picks.map((pick) => ({ contactId: pick.contactId, role: pick.role }))
            });
            const byContact = new Map(this.members.map((member) => [member.contactId, member]));
            (answer ?? []).forEach((member) => byContact.set(member.contactId, member));
            this.members = [...byContact.values()];
            this.picks = [];
            this.pageNumber = 1;
            this.notice = saved;
            this.startFreshPick();
        } catch (error) {
            this.errorMessage = messageOf(error);
            this.busy = false;
            return;
        }
        // Read the group again so the list shows everyone, old and new, as the server has them.
        await this.loadMembers();
        this.busy = false;
    }

    /** Empties the Person picker, sets Part back to Member, and puts the keyboard on the picker. */
    startFreshPick() {
        this.pickedId = null;
        this.pickedRole = 'Member';
        const picker = this.template.querySelector('lightning-record-picker[data-person]');
        if (picker) {
            picker.clearSelection();
            picker.focus();
        }
    }

    async handlePartnerReport() {
        this.busy = true;
        this.errorMessage = null;
        try {
            const rows = await getPartnerReport({ range: yearOf() });
            this.partner = (rows ?? []).find((row) => row.accountId === this.recordId) ?? null;
        } catch (error) {
            this.errorMessage = messageOf(error);
        } finally {
            this.busy = false;
        }
    }
}

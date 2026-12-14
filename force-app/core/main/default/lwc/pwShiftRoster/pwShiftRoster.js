import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { getRecord, getFieldValue, notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import listShiftRoster from '@salesforce/apex/PW_AssignmentController.listShiftRoster';
import assignPeople from '@salesforce/apex/PW_AssignmentController.assignPeople';
import cancelAssignments from '@salesforce/apex/PW_AssignmentController.cancelAssignments';
import CAPACITY from '@salesforce/schema/PW_Shift__c.PW_Capacity__c';
import OPEN_SPOTS from '@salesforce/schema/PW_Shift__c.PW_Open_Spots__c';
import title from '@salesforce/label/c.PW_Shift_Roster_Title';
import spotsLeft from '@salesforce/label/c.PW_Shift_Roster_Spots_Left';
import empty from '@salesforce/label/c.PW_Shift_Roster_Empty';
import loading from '@salesforce/label/c.PW_Shift_Roster_Loading';
import columnName from '@salesforce/label/c.PW_Shift_Roster_Column_Name';
import columnStatus from '@salesforce/label/c.PW_Shift_Roster_Column_Status';
import columnActions from '@salesforce/label/c.PW_Shift_Roster_Column_Actions';
import addPerson from '@salesforce/label/c.PW_Shift_Roster_Add_Person';
import add from '@salesforce/label/c.PW_Shift_Roster_Add';
import added from '@salesforce/label/c.PW_Shift_Roster_Added';
import waitlisted from '@salesforce/label/c.PW_Shift_Roster_Waitlisted';
import notPlaced from '@salesforce/label/c.PW_Shift_Roster_Not_Placed';
import cancel from '@salesforce/label/c.PW_Shift_Roster_Cancel';
import cancelFor from '@salesforce/label/c.PW_Shift_Roster_Cancel_For';
import cancelled from '@salesforce/label/c.PW_Shift_Roster_Cancelled';
import previous from '@salesforce/label/c.PW_Shift_Roster_Previous';
import next from '@salesforce/label/c.PW_Shift_Roster_Next';
import pageStatus from '@salesforce/label/c.PW_Shift_Roster_Page_Status';
import openInConsole from '@salesforce/label/c.PW_Shift_Roster_Open_In_Console';
import unexpected from '@salesforce/label/c.PW_Error_Unexpected';

/** Bookings a coordinator may still cancel from the card. */
const CANCELLABLE = new Set(['Requested', 'Confirmed', 'Waitlisted']);

/** Fills {0}, {1}, ... in a custom label. */
function fill(label, ...values) {
    return values.reduce((text, value, index) => text.replace(`{${index}}`, value), label);
}

/** The plain-language message an Apex call failed with. */
function messageOf(error) {
    const message = error?.body?.message;
    return typeof message === 'string' && message ? message : unexpected;
}

/** A Shift record page card: who is on the shift, spots left, a quick add, and Cancel. */
export default class PwShiftRoster extends LightningElement {
    /** The Shift record Id the page gives the card. */
    @api recordId;
    /** Rows on one page (App Builder design property). */
    @api pageSize = 20;
    /** Email people when they are added or cancelled (App Builder design property). */
    @api notifyPeople = false;

    labels = {
        title,
        empty,
        loading,
        columnName,
        columnStatus,
        columnActions,
        addPerson,
        add,
        cancel,
        previous,
        next,
        openInConsole
    };

    rows = [];
    loaded = false;
    page = 1;
    personId = null;
    busy = false;
    errorMessage = null;
    notice = null;
    reasons = null;

    wiredRoster;

    @wire(getRecord, { recordId: '$recordId', fields: [CAPACITY, OPEN_SPOTS] })
    shift;

    @wire(listShiftRoster, { shiftId: '$recordId' })
    roster(result) {
        this.wiredRoster = result;
        if (result.data) {
            this.rows = result.data;
            this.loaded = true;
            this.errorMessage = null;
        } else if (result.error) {
            this.loaded = true;
            this.errorMessage = messageOf(result.error);
        }
    }

    get spotsText() {
        const capacity = getFieldValue(this.shift?.data, CAPACITY);
        const open = getFieldValue(this.shift?.data, OPEN_SPOTS);
        return capacity == null || open == null ? null : fill(spotsLeft, open, capacity);
    }

    get isEmpty() {
        return this.loaded && !this.errorMessage && this.rows.length === 0;
    }

    get pageCount() {
        return Math.max(1, Math.ceil(this.rows.length / this.size));
    }

    get size() {
        const size = Number(this.pageSize);
        return Number.isInteger(size) && size > 0 ? size : 20;
    }

    get shownRows() {
        const page = Math.min(this.page, this.pageCount);
        return this.rows.slice((page - 1) * this.size, page * this.size).map((row) => ({
            key: row.assignmentId,
            name: row.contactName,
            status: row.status,
            canCancel: CANCELLABLE.has(row.status),
            cancelLabel: fill(cancelFor, row.contactName)
        }));
    }

    get hasPages() {
        return this.pageCount > 1;
    }

    get pageText() {
        return fill(pageStatus, Math.min(this.page, this.pageCount), this.pageCount);
    }

    get onFirstPage() {
        return this.page <= 1;
    }

    get onLastPage() {
        return this.page >= this.pageCount;
    }

    get addDisabled() {
        return this.busy || !this.personId;
    }

    get consoleUrl() {
        return `/app/c__PW_Console#/shifts/roster?shift=${encodeURIComponent(this.recordId ?? '')}`;
    }

    get notify() {
        return this.notifyPeople ? 'Email' : 'None';
    }

    handlePerson(event) {
        this.personId = event.detail?.recordId ?? null;
    }

    handlePrevious() {
        this.page = Math.max(1, this.page - 1);
    }

    handleNext() {
        this.page = Math.min(this.pageCount, this.page + 1);
    }

    async handleAdd() {
        const contactId = this.personId;
        await this.run(async () => {
            const [result] = await assignPeople({
                request: { shiftId: this.recordId, contactIds: [contactId], notify: this.notify }
            });
            this.showResult(result);
        });
    }

    async handleCancel(event) {
        const assignmentId = event.currentTarget.dataset.id;
        const row = this.rows.find((candidate) => candidate.assignmentId === assignmentId);
        await this.run(async () => {
            await cancelAssignments({ request: { assignmentIds: [assignmentId], notify: this.notify } });
            this.notice = fill(cancelled, row?.contactName ?? '');
        });
    }

    showResult(result) {
        if (!result?.assignmentId) {
            this.reasons = notPlaced;
        } else {
            this.notice = result.status === 'Waitlisted' ? waitlisted : added;
        }
    }

    // Runs one change, then reloads the roster and the shift's spots.
    async run(change) {
        this.busy = true;
        this.errorMessage = null;
        this.notice = null;
        this.reasons = null;
        try {
            await change();
            await refreshApex(this.wiredRoster);
            await notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
        } catch (error) {
            this.errorMessage = messageOf(error);
        } finally {
            this.busy = false;
        }
    }
}

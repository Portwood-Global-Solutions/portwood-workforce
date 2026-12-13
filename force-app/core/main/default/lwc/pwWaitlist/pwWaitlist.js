import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import { loadStyle } from 'lightning/platformResourceLoader';
import PW_TOKENS from '@salesforce/resourceUrl/PW_Tokens';
import listWaitlist from '@salesforce/apex/PW_WaitlistController.listWaitlist';
import promoteManually from '@salesforce/apex/PW_WaitlistController.promoteManually';

import title from '@salesforce/label/c.PW_Waitlist_Card_Title';
import empty from '@salesforce/label/c.PW_Waitlist_Card_Empty';
import loading from '@salesforce/label/c.PW_Waitlist_Card_Loading';
import listLabel from '@salesforce/label/c.PW_Waitlist_Card_List_Label';
import position from '@salesforce/label/c.PW_Waitlist_Card_Position';
import eligible from '@salesforce/label/c.PW_Waitlist_Card_Eligible';
import notEligible from '@salesforce/label/c.PW_Waitlist_Card_Not_Eligible';
import promote from '@salesforce/label/c.PW_Waitlist_Card_Promote';
import promoteName from '@salesforce/label/c.PW_Waitlist_Card_Promote_Name';
import promoted from '@salesforce/label/c.PW_Waitlist_Card_Promoted';
import skipped from '@salesforce/label/c.PW_Waitlist_Card_Skipped';
import openInConsole from '@salesforce/label/c.PW_Waitlist_Card_Open_In_Console';
import previous from '@salesforce/label/c.PW_Waitlist_Card_Previous';
import next from '@salesforce/label/c.PW_Waitlist_Card_Next';
import page from '@salesforce/label/c.PW_Waitlist_Card_Page';
import pages from '@salesforce/label/c.PW_Waitlist_Card_Pages';
import unexpected from '@salesforce/label/c.PW_Error_Unexpected';

const DEFAULT_PAGE_SIZE = 10;
const MAX_PAGE_SIZE = 50;
const CONSOLE_PATH = '/app/c__PW_Console#/shifts/waitlist';
const LABELS = { title, empty, loading, listLabel, openInConsole, previous, next, pages, promote };

// Logic sits in module functions and class methods hold no local declarations, because PMD's
// JavaScript parser reads class field initializers, method-local declarations, and assignments of
// undefined as globals.

/** Fills {0}, {1}, ... in a custom label. */
function fill(text, ...values) {
    return values.reduce((result, value, index) => result.replace(`{${index}}`, value), text);
}

/** The plain-language message of an Apex error; the controller already put it in the user's words. */
function messageOf(error) {
    const body = error?.body;
    const fromBody = Array.isArray(body) ? body[0]?.message : body?.message;
    return fromBody || unexpected;
}

/** The page size from the design property, kept between 1 and MAX_PAGE_SIZE. */
function sizeOf(pageSize) {
    const asked = Number.parseInt(pageSize, 10);
    if (Number.isNaN(asked) || asked < 1) {
        return DEFAULT_PAGE_SIZE;
    }
    return Math.min(asked, MAX_PAGE_SIZE);
}

/** The waitlist in line order. */
function inLineOrder(data) {
    return [...data].sort((first, second) => first.position - second.position);
}

/** The rows of one page, ready for the template. */
function rowsFor(entries, pageIndex, size, busy) {
    const start = pageIndex * size;
    return entries.slice(start, start + size).map((entry) => ({
        key: entry.assignmentId,
        assignmentId: entry.assignmentId,
        name: entry.contactName,
        positionText: fill(position, entry.position),
        statusText: entry.stillEligible ? eligible : notEligible,
        statusIcon: entry.stillEligible ? 'utility:check' : 'utility:warning',
        promoteText: fill(promoteName, entry.contactName),
        busy
    }));
}

/** What to tell staff after promoteManually answered for one person. */
function noticeFor(results, assignmentId, entries) {
    const entry = entries.find((item) => item.assignmentId === assignmentId);
    const promotedIds = (results ?? []).flatMap((result) => result.promotedAssignmentIds ?? []);
    return fill(promotedIds.includes(assignmentId) ? promoted : skipped, entry?.contactName ?? '');
}

/**
 * The waitlist of a Shift, in line order, on its record page (card WTL-003). Staff can give a
 * person the spot with Promote, page through a long line, and open the full waitlist in the
 * Console. Data comes from PW_WaitlistController (Waitlist.listWaitlist and promoteManually).
 */
export default class PwWaitlist extends LightningElement {
    /** The Shift record the page shows. */
    @api recordId;
    /** People shown on one page (App Builder design property). */
    @api pageSize = DEFAULT_PAGE_SIZE;
    /** Hide the Open in Console link (App Builder design property). */
    @api hideConsoleLink = false;

    entries;
    loaded;
    errorMessage;
    noticeMessage;
    busyId;
    pageIndex;
    wiredResult;

    connectedCallback() {
        this.entries = this.entries ?? [];
        this.loaded = this.loaded ?? false;
        this.pageIndex = this.pageIndex ?? 0;
        loadStyle(this, PW_TOKENS).catch(() => {
            // The card still works with the default SLDS look when the tokens cannot load.
        });
    }

    @wire(listWaitlist, { shiftId: '$recordId' })
    wiredWaitlist(result) {
        this.wiredResult = result;
        if (result.data) {
            this.entries = inLineOrder(result.data);
            this.errorMessage = null;
            this.loaded = true;
            this.keepPageInRange();
        } else if (result.error) {
            this.entries = [];
            this.errorMessage = messageOf(result.error);
            this.loaded = true;
        }
    }

    get label() {
        return LABELS;
    }

    get size() {
        return sizeOf(this.pageSize);
    }

    get pageCount() {
        return Math.max(1, Math.ceil(this.entries.length / this.size));
    }

    get showConsoleLink() {
        return !this.hideConsoleLink;
    }

    get isLoading() {
        return !this.loaded;
    }

    get isEmpty() {
        return this.loaded && !this.errorMessage && this.entries.length === 0;
    }

    get hasEntries() {
        return this.entries.length > 0;
    }

    get showPager() {
        return this.pageCount > 1;
    }

    get isFirstPage() {
        return this.pageIndex === 0;
    }

    get isLastPage() {
        return this.pageIndex >= this.pageCount - 1;
    }

    get pageText() {
        return fill(page, this.pageIndex + 1, this.pageCount);
    }

    get consoleUrl() {
        return `${CONSOLE_PATH}?shift=${encodeURIComponent(this.recordId ?? '')}`;
    }

    get rows() {
        return rowsFor(this.entries, this.pageIndex, this.size, Boolean(this.busyId));
    }

    handlePrevious() {
        if (!this.isFirstPage) {
            this.pageIndex -= 1;
        }
    }

    handleNext() {
        if (!this.isLastPage) {
            this.pageIndex += 1;
        }
    }

    handlePromote(event) {
        return this.promote(event.currentTarget.dataset.assignmentId);
    }

    async promote(assignmentId) {
        this.busyId = assignmentId;
        this.errorMessage = null;
        this.noticeMessage = null;
        try {
            this.noticeMessage = noticeFor(
                await promoteManually({ assignmentIds: [assignmentId] }),
                assignmentId,
                this.entries
            );
            await refreshApex(this.wiredResult);
            await notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
        } catch (error) {
            this.errorMessage = messageOf(error);
        }
        this.busyId = null;
    }

    keepPageInRange() {
        if (this.pageIndex > this.pageCount - 1) {
            this.pageIndex = this.pageCount - 1;
        }
    }
}

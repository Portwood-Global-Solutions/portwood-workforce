import { LightningElement, api, wire } from 'lwc';
import LOCALE from '@salesforce/i18n/locale';
import TIME_ZONE from '@salesforce/i18n/timeZone';
import listPersonSchedule from '@salesforce/apex/PW_AssignmentController.listPersonSchedule';
import title from '@salesforce/label/c.PW_Person_Schedule_Title';
import upcoming from '@salesforce/label/c.PW_Person_Schedule_Upcoming';
import past from '@salesforce/label/c.PW_Person_Schedule_Past';
import none from '@salesforce/label/c.PW_Person_Schedule_None';
import noneUpcoming from '@salesforce/label/c.PW_Person_Schedule_None_Upcoming';
import nonePast from '@salesforce/label/c.PW_Person_Schedule_None_Past';
import loading from '@salesforce/label/c.PW_Person_Schedule_Loading';
import columnShift from '@salesforce/label/c.PW_Person_Schedule_Column_Shift';
import columnWhen from '@salesforce/label/c.PW_Person_Schedule_Column_When';
import columnStatus from '@salesforce/label/c.PW_Person_Schedule_Column_Status';
import attended from '@salesforce/label/c.PW_Person_Schedule_Attended';
import noShow from '@salesforce/label/c.PW_Person_Schedule_No_Show';
import previous from '@salesforce/label/c.PW_Person_Schedule_Previous';
import next from '@salesforce/label/c.PW_Person_Schedule_Next';
import pageStatus from '@salesforce/label/c.PW_Person_Schedule_Page_Status';
import openInConsole from '@salesforce/label/c.PW_Person_Schedule_Open_In_Console';
import unexpected from '@salesforce/label/c.PW_Error_Unexpected';

const DAY_MS = 24 * 60 * 60 * 1000;
const FINISHED = new Set(['Completed', 'No Show', 'Cancelled']);

/** Fills {0}, {1}, ... in a custom label. */
function fill(label, ...values) {
    return values.reduce((text, value, index) => text.replace(`{${index}}`, value), label);
}

/** yyyy-mm-dd for a moment, in the user's time zone. */
function isoDay(moment) {
    return new Intl.DateTimeFormat('en-CA', { timeZone: TIME_ZONE }).format(moment);
}

/** A positive whole number from a design property, or the fallback. */
function whole(value, fallback) {
    const number = Number(value);
    return Number.isInteger(number) && number > 0 ? number : fallback;
}

/** A Contact record page card: the person's shifts, upcoming first, then past. */
export default class PwPersonSchedule extends LightningElement {
    /** The Contact record Id the page gives the card. */
    @api recordId;
    /** How far back the Past tab looks, in days (App Builder design property). */
    @api daysBack = 365;
    /** How far ahead the Upcoming tab looks, in days (App Builder design property). */
    @api daysAhead = 90;
    /** Rows on one page (App Builder design property). */
    @api pageSize = 10;

    labels = {
        title,
        upcoming,
        past,
        none,
        loading,
        columnShift,
        columnWhen,
        columnStatus,
        previous,
        next,
        openInConsole
    };

    rows = [];
    loaded = false;
    errorMessage = null;
    view = 'upcoming';
    page = 1;
    now = Date.now();

    get range() {
        return {
            startDate: isoDay(new Date(this.now - whole(this.daysBack, 365) * DAY_MS)),
            endDate: isoDay(new Date(this.now + whole(this.daysAhead, 90) * DAY_MS))
        };
    }

    @wire(listPersonSchedule, { contactId: '$recordId', range: '$range' })
    schedule({ data, error }) {
        if (data) {
            this.rows = data;
            this.loaded = true;
            this.errorMessage = null;
        } else if (error) {
            this.loaded = true;
            const message = error?.body?.message;
            this.errorMessage = typeof message === 'string' && message ? message : unexpected;
        }
    }

    get isUpcoming() {
        return this.view === 'upcoming';
    }

    get isPast() {
        return !this.isUpcoming;
    }

    get upcomingVariant() {
        return this.isUpcoming ? 'brand' : 'neutral';
    }

    get pastVariant() {
        return this.isPast ? 'brand' : 'neutral';
    }

    get hasNone() {
        return this.loaded && !this.errorMessage && this.rows.length === 0;
    }

    get emptyText() {
        if (!this.loaded || this.errorMessage || this.rows.length === 0 || this.viewRows.length > 0) {
            return null;
        }
        return this.isUpcoming ? noneUpcoming : nonePast;
    }

    get viewRows() {
        const isPast = (row) => FINISHED.has(row.status) || Date.parse(row.endsAt) < this.now;
        const chosen = this.rows.filter((row) => (this.isUpcoming ? !isPast(row) : isPast(row)));
        const sign = this.isUpcoming ? 1 : -1;
        return chosen.sort((left, right) => sign * (Date.parse(left.startsAt) - Date.parse(right.startsAt)));
    }

    get size() {
        return whole(this.pageSize, 10);
    }

    get pageCount() {
        return Math.max(1, Math.ceil(this.viewRows.length / this.size));
    }

    get shownRows() {
        const page = Math.min(this.page, this.pageCount);
        const when = new Intl.DateTimeFormat(LOCALE, {
            timeZone: TIME_ZONE,
            weekday: 'short',
            month: 'short',
            day: 'numeric',
            hour: 'numeric',
            minute: '2-digit'
        });
        return this.viewRows.slice((page - 1) * this.size, page * this.size).map((row) => ({
            key: row.assignmentId,
            shift: row.roleName,
            when: when.format(new Date(row.startsAt)),
            ...this.statusOf(row)
        }));
    }

    statusOf(row) {
        if (row.status === 'Completed') {
            return { status: fill(attended, row.hours ?? 0), icon: 'utility:check' };
        }
        if (row.status === 'No Show') {
            return { status: noShow, icon: 'utility:close' };
        }
        return { status: row.status, icon: null };
    }

    get hasRows() {
        return this.viewRows.length > 0;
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

    get consoleUrl() {
        return `/app/c__PW_Console#/people/${encodeURIComponent(this.recordId ?? '')}/schedule`;
    }

    showUpcoming() {
        this.view = 'upcoming';
        this.page = 1;
    }

    showPast() {
        this.view = 'past';
        this.page = 1;
    }

    handlePrevious() {
        this.page = Math.max(1, this.page - 1);
    }

    handleNext() {
        this.page = Math.min(this.pageCount, this.page + 1);
    }
}

import { LightningElement, api, wire } from 'lwc';
import { getRecord, getFieldValue, notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import { getObjectInfo } from 'lightning/uiObjectInfoApi';
import LOCALE from '@salesforce/i18n/locale';
import reviewBackgroundCheck from '@salesforce/apex/PW_ProviderSlotsController.reviewBackgroundCheck';
import CHECK from '@salesforce/schema/PW_Background_Check__c';
import STATUS from '@salesforce/schema/PW_Background_Check__c.PW_Status__c';
import COMPLETED_ON from '@salesforce/schema/PW_Background_Check__c.PW_Completed_On__c';
import NOTICE_SENT_ON from '@salesforce/schema/PW_Background_Check__c.PW_Notice_Sent_On__c';
import title from '@salesforce/label/c.PW_Check_Review_Title';
import statusLabel from '@salesforce/label/c.PW_Check_Review_Status';
import completedOn from '@salesforce/label/c.PW_Check_Review_Completed_On';
import noticeSentOn from '@salesforce/label/c.PW_Check_Review_Notice_Sent_On';
import loading from '@salesforce/label/c.PW_Check_Review_Loading';
import nothingToReview from '@salesforce/label/c.PW_Check_Review_Nothing_To_Review';
import decision from '@salesforce/label/c.PW_Check_Review_Decision';
import cleared from '@salesforce/label/c.PW_Check_Review_Cleared';
import notCleared from '@salesforce/label/c.PW_Check_Review_Not_Cleared';
import notClearedHint from '@salesforce/label/c.PW_Check_Review_Not_Cleared_Hint';
import finalHint from '@salesforce/label/c.PW_Check_Review_Final_Hint';
import reason from '@salesforce/label/c.PW_Check_Review_Reason';
import reasonNeeded from '@salesforce/label/c.PW_Check_Review_Reason_Needed';
import save from '@salesforce/label/c.PW_Check_Review_Save';
import saved from '@salesforce/label/c.PW_Check_Review_Saved';
import openInConsole from '@salesforce/label/c.PW_Check_Review_Open_In_Console';
import unexpected from '@salesforce/label/c.PW_Error_Unexpected';

/** The only status a reviewer acts on. */
const NEEDS_REVIEW = 'Needs Review';
const CLEAR = 'Clear';
const NOT_CLEARED = 'Not Cleared';

/** Fills {0}, {1}, ... in a custom label. */
function fill(label, ...values) {
    return values.reduce((text, value, index) => text.replace(`{${index}}`, value), label);
}

/** The plain-language message an Apex call failed with. */
function messageOf(error) {
    const message = error?.body?.message;
    return typeof message === 'string' && message ? message : unexpected;
}

/**
 * A Background Check record page card: the Safety Officer clears a result that needs review, or
 * marks it not cleared with a reason, which starts or finishes the adverse-action steps.
 */
export default class PwBackgroundCheckReview extends LightningElement {
    /** The Background Check record Id the page gives the card. */
    @api recordId;
    /** Show when the result came in and when the first notice went out (App Builder design property). */
    @api showDates;

    labels;
    choice;
    note;
    busy;
    errorMessage;
    notice;
    reasonMissing;

    // Fields start here rather than in their declarations, which PMD's JavaScript parser reads as globals.
    constructor() {
        super();
        this.labels = {
            title,
            statusLabel,
            completedOn,
            noticeSentOn,
            loading,
            nothingToReview,
            decision,
            reason,
            reasonNeeded,
            save,
            openInConsole
        };
        this.choice = null;
        this.note = '';
        this.busy = false;
        this.errorMessage = null;
        this.notice = null;
        this.reasonMissing = false;
    }

    @wire(getObjectInfo, { objectApiName: CHECK })
    checkInfo;

    @wire(getRecord, { recordId: '$recordId', fields: [STATUS, COMPLETED_ON, NOTICE_SENT_ON] })
    check;

    get loaded() {
        return Boolean(this.check?.data || this.check?.error);
    }

    get status() {
        return getFieldValue(this.check?.data, STATUS);
    }

    get resultCameIn() {
        return getFieldValue(this.check?.data, COMPLETED_ON);
    }

    get firstNoticeSent() {
        return getFieldValue(this.check?.data, NOTICE_SENT_ON);
    }

    get showResultDate() {
        return this.showDates && Boolean(this.resultCameIn);
    }

    get showNoticeDate() {
        return this.showDates && Boolean(this.firstNoticeSent);
    }

    /** Only someone who may change Background Checks reviews one, and only while it needs review. */
    get canReview() {
        return this.checkInfo?.data?.updateable === true && this.status === NEEDS_REVIEW;
    }

    get options() {
        return [
            { label: cleared, value: CLEAR },
            { label: notCleared, value: NOT_CLEARED }
        ];
    }

    get hint() {
        return this.firstNoticeSent ? finalHint : notClearedHint;
    }

    get needsReason() {
        return this.choice === NOT_CLEARED;
    }

    get saveDisabled() {
        return this.busy || !this.choice;
    }

    get consoleUrl() {
        return `/app/c__PW_Console#/background-checks?check=${encodeURIComponent(this.recordId ?? '')}`;
    }

    handleChoice(event) {
        this.choice = event.detail.value;
        this.reasonMissing = false;
    }

    handleNote(event) {
        this.note = event.detail.value ?? '';
        this.reasonMissing = false;
    }

    handleSave() {
        if (this.needsReason && !this.note.trim()) {
            this.reasonMissing = true;
            return Promise.resolve();
        }
        return this.submit({
            checkId: this.recordId,
            outcome: this.outcome(),
            note: this.needsReason ? this.note.trim() : null
        });
    }

    async submit(review) {
        this.busy = true;
        this.errorMessage = null;
        this.notice = null;
        try {
            this.showSaved(await reviewBackgroundCheck({ review }));
            await notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
        } catch (error) {
            this.errorMessage = messageOf(error);
        } finally {
            this.busy = false;
        }
    }

    showSaved(result) {
        this.notice = fill(saved, result?.status ?? '', new Intl.DateTimeFormat(LOCALE).format(new Date()));
        this.choice = null;
        this.note = '';
    }

    // Not cleared sends the first notice, or the final one once the first has gone out.
    outcome() {
        if (this.choice === CLEAR) {
            return CLEAR;
        }
        return this.firstNoticeSent ? 'Adverse Action' : 'Pre-Adverse Notice';
    }
}

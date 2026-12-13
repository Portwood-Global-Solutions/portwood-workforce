import { LightningElement, api, wire } from 'lwc';
import { CurrentPageReference } from 'lightning/navigation';
import { FlowNavigationFinishEvent, FlowNavigationNextEvent } from 'lightning/flowSupport';
import { gql, graphql } from 'lightning/graphql';
import LOCALE from '@salesforce/i18n/locale';
import TIME_ZONE from '@salesforce/i18n/timeZone';
import checkEligibility from '@salesforce/apex/PW_EligibilityController.checkEligibility';
import assignPeople from '@salesforce/apex/PW_AssignmentController.assignPeople';
import title from '@salesforce/label/c.PW_Assign_Flow_Title';
import person from '@salesforce/label/c.PW_Assign_Flow_Person';
import pickShift from '@salesforce/label/c.PW_Assign_Flow_Pick_Shift';
import loading from '@salesforce/label/c.PW_Assign_Flow_Loading';
import none from '@salesforce/label/c.PW_Assign_Flow_None';
import columnShift from '@salesforce/label/c.PW_Assign_Flow_Column_Shift';
import columnWhen from '@salesforce/label/c.PW_Assign_Flow_Column_When';
import columnStatus from '@salesforce/label/c.PW_Assign_Flow_Column_Status';
import columnPick from '@salesforce/label/c.PW_Assign_Flow_Column_Pick';
import eligible from '@salesforce/label/c.PW_Assign_Flow_Eligible';
import pick from '@salesforce/label/c.PW_Assign_Flow_Pick';
import pickFor from '@salesforce/label/c.PW_Assign_Flow_Pick_For';
import picked from '@salesforce/label/c.PW_Assign_Flow_Picked';
import assign from '@salesforce/label/c.PW_Assign_Flow_Assign';
import notPlaced from '@salesforce/label/c.PW_Assign_Flow_Not_Placed';
import needPick from '@salesforce/label/c.PW_Assign_Flow_Need_Pick';
import previous from '@salesforce/label/c.PW_Assign_Flow_Previous';
import next from '@salesforce/label/c.PW_Assign_Flow_Next';
import pageStatus from '@salesforce/label/c.PW_Assign_Flow_Page_Status';
import openInConsole from '@salesforce/label/c.PW_Assign_Flow_Open_In_Console';
import unexpected from '@salesforce/label/c.PW_Error_Unexpected';
import reasonCapacityFull from '@salesforce/label/c.PW_Assign_Flow_Reason_Capacity_Full';
import reasonOverlap from '@salesforce/label/c.PW_Assign_Flow_Reason_Overlap';
import reasonMissingWaiver from '@salesforce/label/c.PW_Assign_Flow_Reason_Missing_Waiver';
import reasonExpiredWaiver from '@salesforce/label/c.PW_Assign_Flow_Reason_Expired_Waiver';
import reasonMissingTraining from '@salesforce/label/c.PW_Assign_Flow_Reason_Missing_Training';
import reasonExpiredCredential from '@salesforce/label/c.PW_Assign_Flow_Reason_Expired_Credential';
import reasonBelowMinimumAge from '@salesforce/label/c.PW_Assign_Flow_Reason_Below_Minimum_Age';
import reasonGuardianRequired from '@salesforce/label/c.PW_Assign_Flow_Reason_Guardian_Required';
import reasonMissingSkill from '@salesforce/label/c.PW_Assign_Flow_Reason_Missing_Skill';
import reasonScreeningIncomplete from '@salesforce/label/c.PW_Assign_Flow_Reason_Screening_Incomplete';
import reasonBackgroundCheckNotClear from '@salesforce/label/c.PW_Assign_Flow_Reason_Background_Check_Not_Clear';
import reasonDoNotPlace from '@salesforce/label/c.PW_Assign_Flow_Reason_Do_Not_Place';
import reasonShiftClosed from '@salesforce/label/c.PW_Assign_Flow_Reason_Shift_Closed';
import reasonCustomRule from '@salesforce/label/c.PW_Assign_Flow_Reason_Custom_Rule';

/** Plain words for each reason code Eligibility answers with. */
const REASONS = {
    CapacityFull: reasonCapacityFull,
    Overlap: reasonOverlap,
    MissingWaiver: reasonMissingWaiver,
    ExpiredWaiver: reasonExpiredWaiver,
    MissingTraining: reasonMissingTraining,
    ExpiredCredential: reasonExpiredCredential,
    BelowMinimumAge: reasonBelowMinimumAge,
    GuardianRequired: reasonGuardianRequired,
    MissingSkill: reasonMissingSkill,
    ScreeningIncomplete: reasonScreeningIncomplete,
    BackgroundCheckNotClear: reasonBackgroundCheckNotClear,
    DoNotPlace: reasonDoNotPlace,
    ShiftClosed: reasonShiftClosed,
    CustomRule: reasonCustomRule
};

/** Open shifts that have not started, soonest first; the user's own sharing applies. */
const OPEN_SHIFTS = gql`
    query openShifts($now: DateTime) {
        uiapi {
            query {
                PW_Shift__c(
                    where: { and: [{ PW_Status__c: { eq: "Open" } }, { PW_Start__c: { gt: { value: $now } } }] }
                    orderBy: { PW_Start__c: { order: ASC } }
                    first: 200
                ) {
                    edges {
                        node {
                            Id
                            Name {
                                value
                            }
                            PW_Start__c {
                                value
                            }
                        }
                    }
                }
            }
        }
    }
`;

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
 * The one step of the PW_Assign_To_Shift flow: pick the person (or start from their Contact), see
 * which open shifts they can take (Eligibility.checkEligibility), pick one, and press Assign
 * (Assignment.assignPeople). The flow then shows Done. The component owns the step's one blue
 * button, so the flow passes it nothing and reads nothing back.
 */
export default class PwShiftPicker extends LightningElement {
    /** Shifts on one page, at most 50 (design property). */
    @api pageSize = 20;
    /** The flow's navigation actions on this screen. */
    @api availableActions = [];

    labels = {
        title,
        person,
        pickShift,
        loading,
        none,
        columnShift,
        columnWhen,
        columnStatus,
        columnPick,
        assign,
        previous,
        next,
        openInConsole
    };

    contactId = null;
    shiftId = null;
    shifts = [];
    shiftsLoaded = false;
    page = 1;
    answers = {};
    checking = false;
    busy = false;
    errorMessage = null;
    asked = '';
    variables = { now: new Date().toISOString() };

    @wire(CurrentPageReference)
    pageReference(reference) {
        const attributes = reference?.attributes;
        if (!this.contactId && attributes?.objectApiName === 'Contact' && attributes.recordId) {
            this.contactId = attributes.recordId;
            this.check();
        }
    }

    @wire(graphql, { query: OPEN_SHIFTS, variables: '$variables' })
    openShifts({ data, errors }) {
        if (data) {
            this.shifts = (data.uiapi?.query?.PW_Shift__c?.edges ?? []).map(({ node }) => ({
                Id: node.Id,
                Name: node.Name?.value ?? '',
                PW_Start__c: node.PW_Start__c?.value ?? null
            }));
            this.shiftsLoaded = true;
            this.check();
        } else if (errors) {
            this.shiftsLoaded = true;
            this.errorMessage = errors[0]?.message || unexpected;
        }
    }

    /** Flow calls this before it goes on: the person must be booked through Assign first. */
    @api
    validate() {
        return this.canAssign ? { isValid: true } : { isValid: false, errorMessage: needPick };
    }

    get canAssign() {
        return Boolean(this.contactId && this.shiftId && this.answers[this.shiftId]?.eligible === true);
    }

    get assignDisabled() {
        return this.busy;
    }

    get size() {
        const size = Number(this.pageSize);
        return Number.isInteger(size) && size > 0 ? Math.min(size, 50) : 20;
    }

    get pageCount() {
        return Math.max(1, Math.ceil(this.shifts.length / this.size));
    }

    get pageShifts() {
        const page = Math.min(this.page, this.pageCount);
        return this.shifts.slice((page - 1) * this.size, page * this.size);
    }

    get hasShifts() {
        return this.shifts.length > 0;
    }

    get showNone() {
        return this.shiftsLoaded && !this.hasShifts;
    }

    get rows() {
        const when = new Intl.DateTimeFormat(LOCALE, {
            timeZone: TIME_ZONE,
            weekday: 'short',
            month: 'short',
            day: 'numeric',
            hour: 'numeric',
            minute: '2-digit'
        });
        return this.pageShifts.map((shift) => {
            const answer = this.answers[shift.Id];
            const isPicked = shift.Id === this.shiftId;
            return {
                key: shift.Id,
                name: shift.Name,
                when: shift.PW_Start__c ? when.format(new Date(shift.PW_Start__c)) : '',
                status: this.statusOf(answer),
                cannotPick: answer?.eligible !== true,
                pickLabel: isPicked ? picked : pick,
                pickTitle: fill(pickFor, shift.Name),
                variant: isPicked ? 'brand-outline' : 'neutral',
                pressed: String(isPicked)
            };
        });
    }

    statusOf(answer) {
        if (!answer) {
            return '';
        }
        if (answer.eligible === true) {
            return eligible;
        }
        return (answer.reasons ?? [])
            .filter((reason) => reason.blocking !== false)
            .map((reason) => REASONS[reason.code] ?? REASONS.CustomRule)
            .join(' ');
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
        return this.contactId ? `/app/c__PW_Console#/people/${encodeURIComponent(this.contactId)}/schedule` : null;
    }

    // Checks the person against the shifts on this page that have no answer yet.
    async check() {
        const shiftIds = this.pageShifts.map((shift) => shift.Id).filter((id) => !this.answers[id]);
        const key = `${this.contactId}:${shiftIds.join(',')}`;
        if (!this.contactId || shiftIds.length === 0 || key === this.asked) {
            return;
        }
        this.asked = key;
        this.checking = true;
        this.errorMessage = null;
        try {
            const results = await checkEligibility({ contactIds: [this.contactId], shiftIds });
            const answers = { ...this.answers };
            for (const result of results ?? []) {
                answers[result.shiftId] = result;
            }
            this.answers = answers;
        } catch (error) {
            this.asked = '';
            this.errorMessage = messageOf(error);
        } finally {
            this.checking = false;
        }
    }

    handlePerson(event) {
        this.contactId = event.detail?.recordId ?? null;
        this.answers = {};
        this.asked = '';
        this.shiftId = null;
        this.check();
    }

    handlePick(event) {
        this.shiftId = event.currentTarget.dataset.id;
        this.errorMessage = null;
    }

    handlePrevious() {
        this.page = Math.max(1, this.page - 1);
        this.check();
    }

    handleNext() {
        this.page = Math.min(this.pageCount, this.page + 1);
        this.check();
    }

    // Books the person, then moves the flow on to Done.
    async handleAssign() {
        if (!this.canAssign) {
            this.errorMessage = needPick;
            return;
        }
        this.busy = true;
        this.errorMessage = null;
        try {
            const [result] = await assignPeople({
                request: { shiftId: this.shiftId, contactIds: [this.contactId], notify: 'Email' }
            });
            if (!result?.assignmentId) {
                this.errorMessage = notPlaced;
                return;
            }
            const action = (this.availableActions ?? []).includes('NEXT') ? 'NEXT' : 'FINISH';
            this.dispatchEvent(action === 'NEXT' ? new FlowNavigationNextEvent() : new FlowNavigationFinishEvent());
        } catch (error) {
            this.errorMessage = messageOf(error);
        } finally {
            this.busy = false;
        }
    }
}

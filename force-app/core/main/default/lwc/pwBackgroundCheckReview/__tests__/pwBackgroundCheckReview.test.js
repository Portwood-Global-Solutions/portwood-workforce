import { createElement } from 'lwc';
import * as recordApi from 'lightning/uiRecordApi';
import * as objectInfoApi from 'lightning/uiObjectInfoApi';
import reviewBackgroundCheck from '@salesforce/apex/PW_ProviderSlotsController.reviewBackgroundCheck';
import PwBackgroundCheckReview from 'c/pwBackgroundCheckReview';
import fixtures from '../../../uiBundles/PW_Console/src/api/mocks/fixtures.json';

jest.mock('@salesforce/apex/PW_ProviderSlotsController.reviewBackgroundCheck', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/label/c.PW_Check_Review_Saved', () => ({ default: 'Saved: {0} on {1}' }), {
    virtual: true
});

const CHECK_ID = fixtures.samples.BackgroundCheckView.checkId;

function record(status, noticeSentOn = null) {
    return {
        fields: {
            PW_Status__c: { value: status },
            PW_Completed_On__c: { value: '2026-12-01T15:00:00.000Z' },
            PW_Notice_Sent_On__c: { value: noticeSentOn }
        }
    };
}

async function settle() {
    for (let i = 0; i < 5; i += 1) {
        // Lets promise chains and re-renders finish.
        await Promise.resolve();
    }
}

async function mount({ status = 'Needs Review', noticeSentOn = null, updateable = true, props = {} } = {}) {
    const element = createElement('c-pw-background-check-review', { is: PwBackgroundCheckReview });
    Object.assign(element, { recordId: CHECK_ID, ...props });
    document.body.appendChild(element);
    objectInfoApi.getObjectInfo.emit({ apiName: 'PW_Background_Check__c', updateable });
    recordApi.getRecord.emit(record(status, noticeSentOn));
    await settle();
    return element;
}

function find(element, selector) {
    return element.shadowRoot.querySelector(selector);
}

async function choose(element, value) {
    find(element, 'lightning-radio-group').dispatchEvent(new CustomEvent('change', { detail: { value } }));
    await settle();
}

async function type(element, value) {
    find(element, 'lightning-textarea').dispatchEvent(new CustomEvent('change', { detail: { value } }));
    await settle();
}

async function clickSave(element) {
    find(element, 'lightning-button').click();
    await settle();
}

describe('c-pw-background-check-review', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('renders from mocked Apex (reviewBackgroundCheck) with data from the shared fixtures', async () => {
        reviewBackgroundCheck.mockResolvedValue({ ...fixtures.samples.BackgroundCheckView, status: 'Clear' });
        const element = await mount();
        expect(find(element, 'lightning-button').disabled).toBe(true);
        await choose(element, 'Clear');
        await clickSave(element);
        expect(reviewBackgroundCheck).toHaveBeenCalledWith({
            review: { checkId: CHECK_ID, outcome: 'Clear', note: null }
        });
        expect(find(element, '[role="status"]').textContent).toMatch(/^Saved: Clear on \S/);
        expect(recordApi.notifyRecordUpdateAvailable).toHaveBeenCalledWith([{ recordId: CHECK_ID }]);
    });

    it('every string comes from a custom label, and App Builder shows the dates', async () => {
        const element = await mount({ props: { showDates: true } });
        expect(find(element, 'lightning-card').title).toBe('c.PW_Check_Review_Title');
        expect(find(element, 'lightning-radio-group').label).toBe('c.PW_Check_Review_Decision');
        expect(find(element, 'lightning-radio-group').options.map((option) => option.label)).toEqual([
            'c.PW_Check_Review_Cleared',
            'c.PW_Check_Review_Not_Cleared'
        ]);
        expect(find(element, 'lightning-button').label).toBe('c.PW_Check_Review_Save');
        expect(element.shadowRoot.textContent).toContain('c.PW_Check_Review_Completed_On');
        expect(element.shadowRoot.textContent).toContain('c.PW_Check_Review_Not_Cleared_Hint');
        expect(element.showDates).toBe(true);
    });

    it('the Open in Console link points at the Background Checks screen for this check', async () => {
        const element = await mount();
        const link = find(element, 'a');
        expect(link.getAttribute('href')).toBe(`/app/c__PW_Console#/background-checks?check=${CHECK_ID}`);
        expect(link.textContent).toBe('c.PW_Check_Review_Open_In_Console');
    });

    it('Not cleared needs a reason next to the reason box, and sends the first notice', async () => {
        reviewBackgroundCheck.mockResolvedValue({ ...fixtures.samples.BackgroundCheckView, status: 'Needs Review' });
        const element = await mount();
        await choose(element, 'Not Cleared');
        await type(element, '   ');
        await clickSave(element);
        expect(reviewBackgroundCheck).not.toHaveBeenCalled();
        expect(find(element, 'lightning-textarea + [role="alert"]').textContent.trim()).toBe(
            'c.PW_Check_Review_Reason_Needed'
        );
        await type(element, 'The record shows a match.');
        await clickSave(element);
        expect(reviewBackgroundCheck).toHaveBeenCalledWith({
            review: { checkId: CHECK_ID, outcome: 'Pre-Adverse Notice', note: 'The record shows a match.' }
        });
    });

    it('after the first notice, Not cleared sends the final notice', async () => {
        reviewBackgroundCheck.mockResolvedValue({ ...fixtures.samples.BackgroundCheckView, status: 'Not Eligible' });
        const element = await mount({ noticeSentOn: '2026-12-01' });
        expect(element.shadowRoot.textContent).toContain('c.PW_Check_Review_Final_Hint');
        await choose(element, 'Not Cleared');
        await type(element, 'No reply after the notice.');
        await clickSave(element);
        expect(reviewBackgroundCheck.mock.calls[0][0].review.outcome).toBe('Adverse Action');
    });

    it('someone who cannot change checks sees no Clear or Not cleared choices', async () => {
        const element = await mount({ updateable: false });
        expect(find(element, 'lightning-radio-group')).toBeNull();
        expect(find(element, 'lightning-button')).toBeNull();
        expect(element.shadowRoot.textContent).toContain('c.PW_Check_Review_Nothing_To_Review');
    });

    it('a check that does not need review shows no choices', async () => {
        const element = await mount({ status: 'Clear' });
        expect(find(element, 'lightning-radio-group')).toBeNull();
    });

    describe('shows the message an Apex call fails with', () => {
        const messages = {
            PW_Error_Not_Found: "We couldn't find that. It may have been removed.",
            PW_Error_Prv_Waiting_Period: "The waiting period isn't over yet."
        };

        it.each(Object.keys(messages))('%s', async (labelKey) => {
            reviewBackgroundCheck.mockRejectedValue({ body: { message: messages[labelKey] } });
            const element = await mount();
            await choose(element, 'Clear');
            await clickSave(element);
            expect(find(element, '[role="alert"]').textContent.trim()).toBe(messages[labelKey]);
        });

        it('an unexpected failure', async () => {
            reviewBackgroundCheck.mockRejectedValue(new Error('boom'));
            const element = await mount();
            await choose(element, 'Clear');
            await clickSave(element);
            expect(find(element, '[role="alert"]').textContent.trim()).toBe('c.PW_Error_Unexpected');
        });
    });

    it('shows a loading message until the check arrives, and passes the accessibility check', async () => {
        const element = createElement('c-pw-background-check-review', { is: PwBackgroundCheckReview });
        element.recordId = CHECK_ID;
        document.body.appendChild(element);
        expect(find(element, '[role="status"]').textContent).toBe('c.PW_Check_Review_Loading');
        objectInfoApi.getObjectInfo.emit({ apiName: 'PW_Background_Check__c', updateable: true });
        recordApi.getRecord.emit(record('Needs Review'));
        await settle();
        await expect(element).toBeAccessible();
        expect(find(element, 'lightning-button').variant).toBe('brand');
    });
});

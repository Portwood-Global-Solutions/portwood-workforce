import { strict as assert } from 'node:assert';
import { describe, it } from 'node:test';
import { clipBelowChrome, DATE_REDACTIONS, DEFAULT_REDACTIONS, insideClip, type Redaction } from './capture.ts';

const apply = (rules: Redaction[], text: string): string =>
    rules.reduce((t, r) => t.replace(new RegExp(r.pattern, r.flags ?? 'g'), r.replacement), text);

const VIEWPORT = { width: 1280, height: 800 };
const SCRATCH_BAR = { x: 0, y: 0, width: 1280, height: 44 };
const GLOBAL_HEADER = { x: 0, y: 44, width: 1280, height: 56 };
const APP_BAR = { x: 0, y: 100, width: 1280, height: 40 };

describe('the default redactions', () => {
    it('hide emails, org domains, and record Ids', () => {
        const text = 'ava.reed@example.org on acme-dev-ed.scratch.my.salesforce.com, record a0PPW0000000000301';
        assert.equal(
            apply(DEFAULT_REDACTIONS, text),
            'user@example.com on your-org.my.salesforce.com, record 000000000000000'
        );
    });

    it('leave dates and times a step needs to show', () => {
        const text = 'Saturday, December 13, 2026 9:30 AM to 12/13/2026 1:15 PM, starts 2026-12-13';
        assert.equal(apply(DEFAULT_REDACTIONS, text), text);
    });

    it('keep fixed dates for a step that asks for them', () => {
        assert.equal(apply(DATE_REDACTIONS, 'Dec 13, 2026 at 9:30 AM'), 'Jan 15, 2026 at 9:00 AM');
    });
});

describe('clipBelowChrome', () => {
    it('cuts off the Scratch Org bar, the global header, and the app bar', () => {
        assert.deepEqual(clipBelowChrome([SCRATCH_BAR, GLOBAL_HEADER, APP_BAR], VIEWPORT), {
            x: 0,
            y: 140,
            width: 1280,
            height: 660
        });
    });

    it('leaves a page with no Salesforce chrome alone', () => {
        assert.equal(clipBelowChrome([], VIEWPORT), undefined);
    });

    it('ignores matches lower on the page and hidden ones', () => {
        const lowAlert = { x: 0, y: 600, width: 400, height: 40 };
        const hidden = { x: 0, y: 0, width: 0, height: 0 };
        assert.equal(clipBelowChrome([lowAlert, hidden], VIEWPORT), undefined);
    });

    it('crops to a region with room around it, never above the chrome', () => {
        const card = { x: 900, y: 150, width: 340, height: 300 };
        assert.deepEqual(clipBelowChrome([SCRATCH_BAR, GLOBAL_HEADER, APP_BAR], VIEWPORT, card), {
            x: 884,
            y: 140,
            width: 372,
            height: 326
        });
    });

    it('keeps a region crop inside the viewport', () => {
        const wide = { x: -10, y: 700, width: 1400, height: 200 };
        assert.deepEqual(clipBelowChrome([], VIEWPORT, wide), { x: 0, y: 684, width: 1280, height: 116 });
    });
});

describe('insideClip', () => {
    const clip = { x: 0, y: 140, width: 1280, height: 660 };

    it('sees a button inside the crop', () => {
        assert.equal(insideClip({ x: 1100, y: 400, width: 100, height: 32 }, clip), true);
    });

    it('sees a button below the fold or under the chrome as outside', () => {
        assert.equal(insideClip({ x: 1100, y: 790, width: 100, height: 32 }, clip), false);
        assert.equal(insideClip({ x: 1100, y: 120, width: 100, height: 32 }, clip), false);
    });
});

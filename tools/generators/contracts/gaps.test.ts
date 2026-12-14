// A41: contracts:gaps names a live service that lacks an operation its contract interface declares.
// Run: npm run test:contracts

import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { findGaps, signatures } from './gaps.ts';

const CONTRACT = `public interface PW_IHoursEntryService {
    /** Totals for people. */
    List<PW_HoursTotalsDto> getHoursTotals(List<Id> contactIds, PW_DateRangeDto range);
    PW_HoursSumDto sumHours(PW_HoursSumQueryDto query);
}`;

/** A live Hours entry service with the given members. */
function hoursService(members: string): string {
    return `public with sharing class PW_HoursEntryService implements PW_IHoursEntryService {\n${members}\n}`;
}

describe('contracts:gaps (A41)', () => {
    it('reads method names and parameter types, ignoring comments and names', () => {
        assert.deepEqual([...signatures(CONTRACT)].sort(), [
            'getHoursTotals(list<id>, pw_daterangedto)',
            'sumHours(pw_hourssumquerydto)'
        ]);
    });

    it('names each missing method, including one whose inputs changed', () => {
        const live = hoursService(`    public List<PW_HoursTotalsDto> getHoursTotals(List<Id> contactIds) {
        if (contactIds.isEmpty()) { return new List<PW_HoursTotalsDto>(); }
        return null;
    }`);
        const gaps = findGaps(
            new Map([
                ['PW_IHoursEntryService', CONTRACT],
                ['PW_HoursEntryService', live]
            ])
        );
        assert.deepEqual(
            gaps.map((gap) => `${gap.service} ${gap.method}`),
            [
                'PW_HoursEntryService getHoursTotals(list<id>, pw_daterangedto)',
                'PW_HoursEntryService sumHours(pw_hourssumquerydto)'
            ]
        );
    });

    it('skips the generated stubs and tests, and passes a complete service', () => {
        const complete =
            hoursService(`    public List<PW_HoursTotalsDto> getHoursTotals(List<Id> contactIds, PW_DateRangeDto range) { return null; }
    public PW_HoursSumDto sumHours(PW_HoursSumQueryDto query) { return null; }`);
        const stub = 'public class PW_HoursEntryServiceStub implements PW_IHoursEntryService {}';
        assert.deepEqual(
            findGaps(
                new Map([
                    ['PW_IHoursEntryService', CONTRACT],
                    ['PW_HoursEntryService', complete],
                    ['PW_HoursEntryServiceStub', stub]
                ])
            ),
            []
        );
    });
});

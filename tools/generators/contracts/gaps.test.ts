// A41: contracts:gaps names a live service that lacks an operation its contract interface declares.
// Run: npm run test:contracts

import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { findGaps, inheritedSignatures, signatures } from './gaps.ts';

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

    it('counts a method inherited from a Portwood base class the service extends (PLT-017)', () => {
        const live = `public with sharing class PW_HoursEntryService extends PW_HoursEntryStandIns implements PW_IHoursEntryService {
    public List<PW_HoursTotalsDto> getHoursTotals(List<Id> contactIds, PW_DateRangeDto range) { return null; }
}`;
        const base = `public abstract inherited sharing class PW_HoursEntryStandIns {
    public virtual PW_HoursSumDto sumHours(PW_HoursSumQueryDto query) { return null; }
}`;
        const classes = new Map([
            ['PW_IHoursEntryService', CONTRACT],
            ['PW_HoursEntryService', live],
            ['PW_HoursEntryStandIns', base]
        ]);
        assert.deepEqual(findGaps(classes), []);
        assert.deepEqual([...inheritedSignatures('PW_HoursEntryService', classes)].sort(), [
            'getHoursTotals(list<id>, pw_daterangedto)',
            'sumHours(pw_hourssumquerydto)'
        ]);
    });

    it('still names a method neither the service nor its base has, and stops at a loop', () => {
        const live = `public with sharing class PW_HoursEntryService extends PW_HoursEntryStandIns implements PW_IHoursEntryService {
    public List<PW_HoursTotalsDto> getHoursTotals(List<Id> contactIds, PW_DateRangeDto range) { return null; }
}`;
        const looping = 'public abstract class PW_HoursEntryStandIns extends PW_HoursEntryService {}';
        assert.deepEqual(
            findGaps(
                new Map([
                    ['PW_IHoursEntryService', CONTRACT],
                    ['PW_HoursEntryService', live],
                    ['PW_HoursEntryStandIns', looping]
                ])
            ).map((gap) => gap.method),
            ['sumHours(pw_hourssumquerydto)']
        );
    });
});

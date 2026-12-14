// Tests for the sample data generator's plan rules: node --test tools/sample-data/*.test.ts
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { test } from 'node:test';
import { findQueries, findQuery, sampleDigestField } from './find.ts';
import { SAMPLE_DIGEST_MARK, generate } from './generate.ts';
import type { Dataset, GenRecord } from './generate.ts';
import { DEFAULT_PLAN, loadOrder, readPlan, sampleKeyField } from './plan.ts';
import type { Plan, PlanField, PlanObject, PlanRule } from './plan.ts';
import { SIZES, countsFor } from './sizes.ts';
import type { Size } from './sizes.ts';
import { GUARDED_OBJECTS, SEED_CLASS, missingSeedClass, planRollups, saveRoute } from './load.ts';
import { lateLinksOf } from './partners.ts';
import { treeRecord } from './tree.ts';

const PLAN = readPlan(DEFAULT_PLAN);
const TODAY = '2026-12-13';
const ZONE = 'America/Chicago';

function build(size: Size, seed = 'portwood', plan: Plan = PLAN): Dataset {
    return generate({ plan, counts: countsFor(plan, size), seed, size, today: TODAY, timeZone: ZONE });
}

const DATASETS = new Map<Size, Dataset>(SIZES.map((size) => [size, build(size)]));

function dataset(size: Size): Dataset {
    const found = DATASETS.get(size);
    assert.ok(found);
    return found;
}

function serialize(data: Dataset): string {
    return JSON.stringify(
        data.records.map((record) => [
            record.ref,
            [...record.values].sort(),
            [...record.refs].sort(),
            [...record.userFields].sort()
        ])
    );
}

function ageOf(birthdate: unknown): number {
    assert.equal(typeof birthdate, 'string');
    const born = new Date(`${String(birthdate)}T00:00:00.000Z`);
    const today = new Date(`${TODAY}T00:00:00.000Z`);
    let age = today.getUTCFullYear() - born.getUTCFullYear();
    if (
        today.getUTCMonth() < born.getUTCMonth() ||
        (today.getUTCMonth() === born.getUTCMonth() && today.getUTCDate() < born.getUTCDate())
    ) {
        age -= 1;
    }
    return age;
}

function planObject(name: string, plan: Plan = PLAN): PlanObject {
    const object = plan.objects.find((candidate) => candidate.apiName === name);
    assert.ok(object, `${name} is in the plan`);
    return object;
}

function ruleOf(object: string, field: string): PlanRule {
    const found = planObject(object).fields.find((candidate) => candidate.apiName === field);
    assert.ok(found, `${object}.${field} is in the plan`);
    return found.rule;
}

function contactOf(data: Dataset, record: GenRecord): GenRecord {
    const contact = data.byRef.get(record.refs.get('PW_Contact__c') ?? '');
    assert.ok(contact, `${record.ref} has a contact`);
    return contact;
}

function field(apiName: string, rule: PlanRule, extra: Partial<PlanField> = {}): PlanField {
    return { apiName, type: 'Text', length: 80, required: false, writable: true, rule, ...extra };
}

function object(apiName: string, count: number, fields: PlanField[], extra: Partial<PlanObject> = {}): PlanObject {
    return {
        apiName,
        area: 'test',
        label: apiName,
        count,
        fixedCount: false,
        unique: [],
        dependsOn: [],
        name: { type: 'Text', rule: { kind: 'pattern', pattern: `${apiName} {n}` } },
        fields,
        ...extra
    };
}

test('every kind in the plan has a rule in the tool (the plan generates at every size)', () => {
    for (const size of SIZES) {
        assert.ok(dataset(size).records.length > 0);
    }
});

test('the same seed and day give the same records; another seed gives other records', () => {
    for (const size of SIZES) {
        assert.equal(serialize(build(size)), serialize(dataset(size)), `${size} is repeatable`);
    }
    assert.notEqual(serialize(build('regression', 'another seed')), serialize(dataset('regression')));
});

test('every record of an object with a sample key gets a key that is set, short enough, and unique', () => {
    const keyed = PLAN.objects.filter((candidate) => sampleKeyField(candidate) !== undefined);
    assert.ok(keyed.length > 50);
    for (const size of SIZES) {
        const data = dataset(size);
        for (const candidate of keyed) {
            const key = sampleKeyField(candidate) ?? '';
            const values = (data.byType.get(candidate.apiName) ?? []).map((record) => record.values.get(key));
            for (const value of values) {
                assert.equal(typeof value, 'string', `${candidate.apiName} key is set`);
                assert.ok(String(value).length <= 40, `${String(value)} fits Text(40)`);
                assert.match(String(value), /^sd-[0-9a-f]{12}-\d+$/);
            }
            assert.equal(new Set(values).size, values.length, `${size} ${candidate.apiName} keys never repeat`);
        }
    }
    // Story-made household accounts carry a key too.
    const households = (dataset('demo').byType.get('Account') ?? []).filter((record) => record.fromStory);
    assert.ok(households.length > 0);
    assert.ok(households.every((record) => typeof record.values.get('PW_Seed_Ref__c') === 'string'));
    const other = build('regression', 'another seed');
    assert.notEqual(
        other.byType.get('PW_Chapter__c')?.[0]?.values.get('PW_Seed_Ref__c'),
        dataset('regression').byType.get('PW_Chapter__c')?.[0]?.values.get('PW_Seed_Ref__c')
    );
});

test('unique pairs on join objects never repeat at any size', () => {
    const joins = PLAN.objects.filter((candidate) => candidate.unique.length > 0);
    assert.ok(joins.length >= 5);
    for (const size of SIZES) {
        const data = dataset(size);
        for (const join of joins) {
            const records = data.byType.get(join.apiName) ?? [];
            assert.ok(records.length > 0, `${size} makes ${join.apiName}`);
            const pairs = records.map((record) => join.unique.map((name) => record.refs.get(name) ?? '').join('|'));
            assert.ok(
                pairs.every((pair) => !pair.split('|').includes('')),
                `${join.apiName} pairs are full`
            );
            assert.equal(new Set(pairs).size, pairs.length, `${size} ${join.apiName} pairs never repeat`);
        }
    }
});

test('a unique pair caps the count at the pairs there are, and says so', () => {
    const left = object('T_Left__c', 2, []);
    const right = object('T_Right__c', 3, []);
    const join = object(
        'T_Join__c',
        50,
        [
            field('T_Left__c', { kind: 'parent' }, { type: 'MasterDetail', referenceTo: 'T_Left__c' }),
            field('T_Right__c', { kind: 'parent' }, { type: 'Lookup', referenceTo: 'T_Right__c' })
        ],
        { unique: ['T_Left__c', 'T_Right__c'] }
    );
    const plan: Plan = { version: 1, objects: [left, right, join] };
    const data = generate({
        plan,
        counts: new Map([
            ['T_Left__c', 2],
            ['T_Right__c', 3],
            ['T_Join__c', 50]
        ]),
        seed: 's',
        size: 'demo',
        today: TODAY,
        timeZone: ZONE
    });
    const records = data.byType.get('T_Join__c') ?? [];
    assert.equal(records.length, 6);
    assert.equal(
        new Set(records.map((record) => `${record.refs.get('T_Left__c')}|${record.refs.get('T_Right__c')}`)).size,
        6
    );
    assert.equal(data.notes.length, 1);
});

test('fixedCount objects keep the plan count at every size, and the generator makes that many', () => {
    const fixed = PLAN.objects.filter((candidate) => candidate.fixedCount);
    assert.ok(fixed.length > 0);
    for (const size of SIZES) {
        const counts = countsFor(PLAN, size);
        for (const candidate of fixed) {
            assert.equal(counts.get(candidate.apiName), candidate.count, `${size} ${candidate.apiName} count`);
            assert.equal(dataset(size).byType.get(candidate.apiName)?.length, candidate.count);
        }
    }
});

test('guardian: set only for minors, always an adult, and the household manager for a household minor', () => {
    const rule = ruleOf('Contact', 'PW_Guardian__c');
    assert.equal(rule.kind, 'guardian');
    const minorBelow = Number(rule['minorBelow']);
    for (const size of SIZES) {
        const data = dataset(size);
        const contacts = data.byType.get('Contact') ?? [];
        let minors = 0;
        for (const contact of contacts) {
            const minor = ageOf(contact.values.get('Birthdate')) < minorBelow;
            const guardian = data.byRef.get(contact.refs.get('PW_Guardian__c') ?? '');
            assert.equal(contact.refs.has('PW_Guardian__c'), minor, `${size} ${contact.ref} guardian iff minor`);
            if (minor) {
                minors += 1;
                assert.ok(guardian && ageOf(guardian.values.get('Birthdate')) >= minorBelow, 'guardian is an adult');
                assert.ok(guardian.index < contact.index, 'guardian is made first');
                const account = contact.refs.get('AccountId');
                if (account !== undefined && data.byRef.get(account)?.fromStory === true) {
                    assert.equal(guardian.refs.get('AccountId'), account, 'household minor: guardian lives there');
                    assert.equal(guardian.values.get('PW_Manages_Household__c'), true, 'and manages it');
                }
            }
        }
        assert.ok(minors > 0, `${size} has minors`);
    }
});

test('household: about share of people in family accounts, everyone else alone, one manager each', () => {
    const rule = ruleOf('Contact', 'AccountId');
    assert.equal(rule.kind, 'household');
    assert.equal(rule['solo'], true);
    const data = dataset('demo');
    const contacts = data.byType.get('Contact') ?? [];
    const accounts = data.byType.get('Account') ?? [];
    const households = accounts.filter((record) => record.fromStory);
    const [low, high] = rule['size'] as [number, number];
    let inFamilies = 0;
    const familyNames: unknown[] = [];
    for (const account of households) {
        assert.equal(account.values.get(String(rule['accountFlag'])), true);
        const members = contacts.filter((contact) => contact.refs.get('AccountId') === account.ref);
        assert.ok(
            members.length === 1 || (members.length >= low && members.length <= high),
            'household size follows the rule'
        );
        const managers = members.filter((member) => member.values.get(String(rule['managerFlag'])) === true);
        assert.equal(managers.length, 1);
        assert.equal(account.values.get('Name'), `${String(managers[0]?.values.get('LastName'))} Household`);
        if (members.length > 1) {
            inFamilies += members.length;
            familyNames.push(account.values.get('Name'));
        }
    }
    assert.ok(familyNames.length > 0, 'some people live in family households');
    assert.ok(Math.abs(inFamilies - contacts.length * Number(rule['share'])) <= high);
    assert.ok(
        contacts.every((contact) => contact.refs.has('AccountId')),
        'every person has a household account (solo), so staff sharing can reach them'
    );
    assert.ok(
        accounts
            .filter((record) => !record.fromStory)
            .every((record) => record.values.get('PW_Is_Household__c') === false)
    );
    assert.equal(new Set(familyNames).size, familyNames.length, 'no two family households share a name');
});

test("byAge and copy: a minor's waiver is accepted by their guardian; group members are Minor only when minors", () => {
    assert.equal(ruleOf('PW_Waiver_Acceptance__c', 'PW_Accepted_By__c').kind, 'byAge');
    assert.equal(ruleOf('PW_Group_Member__c', 'PW_Member_Type__c').kind, 'byAge');
    for (const size of SIZES) {
        const data = dataset(size);
        const waivers = data.byType.get('PW_Waiver_Acceptance__c') ?? [];
        let byGuardian = 0;
        for (const waiver of waivers) {
            const contact = contactOf(data, waiver);
            const minor = ageOf(contact.values.get('Birthdate')) < 18;
            assert.equal(waiver.values.get('PW_Accepted_By__c'), minor ? 'Guardian' : 'Self');
            assert.equal(waiver.refs.get('PW_Guardian__c'), minor ? contact.refs.get('PW_Guardian__c') : undefined);
            byGuardian += minor ? 1 : 0;
        }
        assert.ok(byGuardian > 0, `${size} has a waiver accepted by a guardian`);
        assert.equal(waivers[0]?.values.get('PW_Accepted_By__c'), 'Guardian', "the first waiver is a minor's");
        for (const member of data.byType.get('PW_Group_Member__c') ?? []) {
            const minor = ageOf(contactOf(data, member).values.get('Birthdate')) < 18;
            const type = member.values.get('PW_Member_Type__c');
            assert.equal(type === 'Minor', minor, `${member.ref} is Minor iff a minor`);
            assert.ok(minor || type === 'Leader' || type === 'Member');
        }
    }
});

test('writable: false fields are never written, even when a rule would fill them', () => {
    for (const size of SIZES) {
        const data = dataset(size);
        for (const candidate of PLAN.objects) {
            for (const locked of candidate.fields.filter((entry) => !entry.writable)) {
                for (const record of data.byType.get(candidate.apiName) ?? []) {
                    assert.ok(!record.values.has(locked.apiName) && !record.refs.has(locked.apiName));
                    assert.ok(!record.userFields.has(locked.apiName));
                    const tree = treeRecord(record, { resolve: (ref) => `@${ref}`, userId: '005000000000000AAA' });
                    assert.ok(!(locked.apiName in tree), `${candidate.apiName}.${locked.apiName} is not sent`);
                }
            }
        }
    }
    const plan: Plan = {
        version: 1,
        objects: [
            object('T_Locked__c', 5, [field('T_Text__c', { kind: 'pattern', pattern: 'x{n}' }, { writable: false })])
        ]
    };
    const data = generate({
        plan,
        counts: new Map([['T_Locked__c', 5]]),
        seed: 's',
        size: 'demo',
        today: TODAY,
        timeZone: ZONE
    });
    assert.ok((data.byType.get('T_Locked__c') ?? []).every((record) => !record.values.has('T_Text__c')));
});

test('unique fields never repeat, even when the rule has fewer values than records', () => {
    for (const size of SIZES) {
        const data = dataset(size);
        for (const candidate of PLAN.objects) {
            for (const unique of candidate.fields.filter((entry) => entry.unique === true)) {
                const values = (data.byType.get(candidate.apiName) ?? [])
                    .map((record) => record.values.get(unique.apiName))
                    .filter((value) => value !== undefined);
                assert.equal(new Set(values).size, values.length, `${size} ${candidate.apiName}.${unique.apiName}`);
            }
        }
    }
    const plan: Plan = {
        version: 1,
        objects: [
            object('T_Unique__c', 12, [
                field('T_Color__c', { kind: 'list', values: ['Red', 'Blue'] }, { unique: true, length: 10 })
            ])
        ]
    };
    const data = generate({
        plan,
        counts: new Map([['T_Unique__c', 12]]),
        seed: 's',
        size: 'demo',
        today: TODAY,
        timeZone: ZONE
    });
    const values = (data.byType.get('T_Unique__c') ?? []).map((record) => String(record.values.get('T_Color__c')));
    assert.equal(new Set(values).size, 12);
    assert.ok(values.every((value) => value.length <= 10));
});

test('reset finds records with no manifest: by sample key, by sample digest, or by a parent key', () => {
    const chapter = findQuery(planObject('PW_Chapter__c'), PLAN);
    assert.equal(chapter?.soql, 'SELECT Id FROM PW_Chapter__c WHERE PW_Seed_Ref__c != null');
    const digested = object('T_Digested__c', 3, [
        field('T_Blank_Sometimes__c', { kind: 'digest', blank: 0.5 }),
        field('T_Locked__c', { kind: 'digest' }, { writable: false }),
        field('T_Digest__c', { kind: 'digest' }, { unique: true })
    ]);
    assert.equal(sampleDigestField(digested)?.apiName, 'T_Digest__c');
    assert.equal(
        findQuery(digested, PLAN)?.soql,
        `SELECT Id FROM T_Digested__c WHERE T_Digest__c LIKE '${SAMPLE_DIGEST_MARK}%'`
    );
    const digests = generate({
        plan: { ...PLAN, objects: [digested] },
        counts: new Map([['T_Digested__c', 3]]),
        seed: 's',
        size: 'demo',
        today: TODAY,
        timeZone: ZONE
    });
    for (const record of digests.byType.get('T_Digested__c') ?? []) {
        const value = String(record.values.get('T_Digest__c'));
        assert.match(value, /^[0-9a-f]{64}$/);
        assert.ok(value.startsWith(SAMPLE_DIGEST_MARK));
    }
    const keyless = object('T_Child__c', 1, [
        field('PW_Contact__c', { kind: 'parent' }, { type: 'Lookup', required: true, referenceTo: 'Contact' })
    ]);
    assert.equal(
        findQuery(keyless, PLAN)?.soql,
        'SELECT Id FROM T_Child__c WHERE PW_Contact__r.PW_Seed_Ref__c != null'
    );
    assert.equal(findQuery(object('T_Alone__c', 1, []), PLAN), undefined);
    for (const name of ['PW_Portal_Session__c', 'PW_Login_Challenge__c', 'PW_Rate_Limit_Bucket__c']) {
        assert.ok(
            PLAN.objects.every((candidate) => candidate.apiName !== name),
            `${name} has no sample records: only Portwood Apex makes it`
        );
    }
});

test('reset also removes provider records scripts made on sample people, so the people can go', () => {
    const soql = (name: string): string[] => findQueries(planObject(name), PLAN).map((query) => query.soql);
    for (const name of ['PW_Background_Check__c', 'PW_Expense_Claim__c']) {
        assert.deepEqual(soql(name), [
            `SELECT Id FROM ${name} WHERE PW_Seed_Ref__c != null`,
            `SELECT Id FROM ${name} WHERE PW_Contact__r.PW_Seed_Ref__c != null`
        ]);
    }
    assert.deepEqual(soql('PW_Payout__c'), ['SELECT Id FROM PW_Payout__c WHERE PW_Contact__r.PW_Seed_Ref__c != null']);
    assert.deepEqual(soql('PW_Payout_Batch__c'), [
        'SELECT Id FROM PW_Payout_Batch__c WHERE Id IN (SELECT PW_Payout_Batch__c FROM PW_Payout__c WHERE PW_Contact__r.PW_Seed_Ref__c != null)'
    ]);
    // A keyed object with no required sample parent keeps its one query.
    assert.equal(soql('PW_Chapter__c').length, 1);
    // Payouts go before their batches, and every provider row before the people.
    const order = loadOrder(PLAN);
    assert.ok(order.indexOf('PW_Payout_Batch__c') < order.indexOf('PW_Payout__c'));
    assert.ok(order.indexOf('Contact') < order.indexOf('PW_Background_Check__c'));
});

test('household accounts are made before their people, and removed after them', () => {
    const order = loadOrder(PLAN);
    assert.ok(order.indexOf('Account') < order.indexOf('Contact'));
    const records = dataset('regression').records;
    const firstAccount = records.findIndex((record) => record.type === 'Account');
    const firstContact = records.findIndex((record) => record.type === 'Contact');
    assert.ok(firstAccount < firstContact);
});

function groupsAndMembers(data: Dataset): { groups: GenRecord[]; members: GenRecord[] } {
    return {
        groups: data.byType.get('PW_Volunteer_Group__c') ?? [],
        members: data.byType.get('PW_Group_Member__c') ?? []
    };
}

test('SET-015: every group with a Leader has exactly one Leader member, and it is the Leader, an adult', () => {
    for (const size of SIZES) {
        const data = dataset(size);
        const { groups, members } = groupsAndMembers(data);
        for (const group of groups) {
            const leader = group.refs.get('PW_Leader__c');
            const leaders = members.filter(
                (member) =>
                    member.refs.get('PW_Volunteer_Group__c') === group.ref &&
                    member.values.get('PW_Member_Type__c') === 'Leader'
            );
            if (leader === undefined) {
                assert.equal(leaders.length, 0, `${size} ${group.ref} has no Leader member`);
                continue;
            }
            assert.equal(leaders.length, 1, `${size} ${group.ref} has one Leader member`);
            assert.equal(leaders[0]?.refs.get('PW_Contact__c'), leader);
            assert.ok(ageOf(data.byRef.get(leader)?.values.get('Birthdate')) >= 18, 'the Leader is an adult');
        }
        assert.ok(
            groups.some((group) => group.refs.has('PW_Leader__c')),
            `${size} has led groups`
        );
    }
});

test('SET-015: each Corporate Partner has 3 to 5 adult employees, its Partner Contact among them, none from a family', () => {
    for (const size of SIZES) {
        const data = dataset(size);
        const contacts = data.byType.get('Contact') ?? [];
        const accounts = data.byType.get('Account') ?? [];
        const partners = accounts.filter((account) => account.values.get('PW_Is_Corporate_Partner__c') === true);
        assert.ok(partners.length > 0, `${size} has a corporate partner`);
        const links = lateLinksOf(data);
        for (const partner of partners) {
            const staff = contacts.filter((contact) => contact.refs.get('AccountId') === partner.ref);
            assert.ok(staff.length >= 3 && staff.length <= 5, `${size} ${partner.ref} has ${staff.length} employees`);
            for (const person of staff) {
                assert.ok(ageOf(person.values.get('Birthdate')) >= 18, 'employees are adults');
                assert.equal(person.values.get('PW_Manages_Household__c'), false, 'and manage no household');
            }
            assert.equal(partner.refs.has('PW_Partner_Contact__c'), false, 'the Partner Contact is a late link');
            const link = links.filter((candidate) => candidate.ref === partner.ref);
            assert.equal(link.length, 1);
            assert.equal(link[0]?.field, 'PW_Partner_Contact__c');
            assert.ok(
                staff.some((person) => person.ref === link[0]?.target),
                'the Partner Contact works there'
            );
            // The partner loads before its people.
            assert.ok(data.records.indexOf(partner) < Math.min(...staff.map((person) => data.records.indexOf(person))));
        }
        // Nobody left in a household of one that no one lives in, and no family member moved.
        const homes = accounts.filter((account) => account.fromStory);
        for (const home of homes) {
            assert.ok(
                contacts.some((contact) => contact.refs.get('AccountId') === home.ref),
                `${home.ref} has people`
            );
        }
        assert.ok(contacts.every((contact) => data.byRef.has(contact.refs.get('AccountId') ?? '')));
    }
});

test('SET-015: Company Team groups of a partner are led by, and made of, its employees', () => {
    let teams = 0;
    for (const size of SIZES) {
        for (const seed of ['portwood', 'teams-1', 'teams-2']) {
            const data = size === 'volume' && seed !== 'portwood' ? undefined : build(size, seed);
            if (data === undefined) {
                continue;
            }
            const contacts = data.byType.get('Contact') ?? [];
            const { groups, members } = groupsAndMembers(data);
            for (const group of groups) {
                const account = data.byRef.get(group.refs.get('PW_Account__c') ?? '');
                if (
                    group.values.get('PW_Group_Type__c') !== 'Company Team' ||
                    account?.values.get('PW_Is_Corporate_Partner__c') !== true
                ) {
                    continue;
                }
                teams += 1;
                const staff = new Set(
                    contacts.filter((contact) => contact.refs.get('AccountId') === account.ref).map((c) => c.ref)
                );
                assert.ok(staff.has(group.refs.get('PW_Leader__c') ?? ''), `${group.ref} is led by an employee`);
                for (const member of members.filter((m) => m.refs.get('PW_Volunteer_Group__c') === group.ref)) {
                    assert.ok(staff.has(member.refs.get('PW_Contact__c') ?? ''), `${member.ref} is an employee`);
                }
            }
        }
    }
    assert.ok(teams > 0, 'some seed makes a Company Team of a partner');
});

test('SET-015: the same seed gives the same employees, leaders, and late links twice', () => {
    const first = build('demo', 'twice');
    const second = build('demo', 'twice');
    assert.equal(serialize(first), serialize(second));
    assert.deepEqual(lateLinksOf(first), lateLinksOf(second));
});

test('SET-015: the roll-ups run Contacts then groups, 200 Ids a run, and one missing from the org is skipped', () => {
    const data = build('demo', 'rollups');
    const ids: Record<string, string> = {};
    let next = 0;
    for (const record of data.records) {
        next += 1;
        ids[record.ref] = `a00${String(next).padStart(15, '0')}`;
    }
    const contacts = (data.byType.get('Contact') ?? []).length;
    const both = planRollups(new Set(['PW_HoursEntryService', 'PW_GroupsRollupService']), data, { ids });
    assert.deepEqual(
        both.map((step) => step.rollup.type),
        ['Contact', 'PW_Volunteer_Group__c']
    );
    assert.equal(both[0]?.chunks?.flat().length, contacts);
    assert.ok((both[0]?.chunks ?? []).every((chunk) => chunk.length <= 200));
    assert.match(
        both[0]?.rollup.script(['a00000000000000001']) ?? '',
        /PW_HoursServices\.entry\(\)\.recalculateTotals/
    );
    assert.match(
        both[1]?.rollup.script(['a00000000000000001']) ?? '',
        /PW_GroupsServices\.rollup\(\)\.recalculateGroupHours/
    );
    const noGroups = planRollups(new Set(['PW_HoursEntryService']), data, { ids });
    assert.equal(noGroups[1]?.chunks, undefined, 'a roll-up whose class is missing is skipped');
    assert.ok(noGroups[0]?.chunks !== undefined, 'and the other still runs');
    assert.ok(planRollups(new Set(), data, { ids }).every((step) => step.chunks === undefined));
});

test('SET-017: Background Check and Expense Claim chunks go to PW_SeedGuardedRecords, every other to sObject Collections', () => {
    assert.deepEqual(saveRoute('PW_Background_Check__c', 'PW_Seed_Ref__c'), {
        path: '/services/apexrest/portwood/seed/guarded?keyField=PW_Seed_Ref__c',
        method: 'POST'
    });
    assert.equal(saveRoute('PW_Expense_Claim__c', undefined).path, '/services/apexrest/portwood/seed/guarded');
    assert.deepEqual(saveRoute('Contact', 'PW_Seed_Ref__c'), {
        path: '/services/data/v67.0/composite/sobjects/Contact/PW_Seed_Ref__c',
        method: 'PATCH'
    });
    assert.equal(saveRoute('PW_Chapter__c', undefined).path, '/services/data/v67.0/composite/sobjects');
    // Every object with a guard in score/contracts is routed, and the plan seeds both.
    const contracts = readFileSync('score/contracts/provider-slots.yaml', 'utf8');
    assert.match(contracts, /PW_BackgroundCheckGuard:\s*\n\s*object: BackgroundCheck/);
    assert.match(contracts, /PW_ExpenseClaimGuard:\s*\n\s*object: ExpenseClaim/);
    for (const type of GUARDED_OBJECTS) {
        assert.ok((dataset('demo').byType.get(type) ?? []).length > 0, `the demo seeds ${type}`);
    }
    const message = missingSeedClass(['PW_Background_Check__c']);
    assert.match(message, /Nothing was loaded/);
    assert.match(message, /force-app\/scratch-only/);
});

test('SET-017: no file under force-app/core or force-app/portal names PW_SeedGuardedRecords', () => {
    const walk = (folder: string): string[] =>
        readdirSync(folder, { withFileTypes: true }).flatMap((entry) =>
            entry.isDirectory()
                ? entry.name === 'node_modules' || entry.name === 'dist'
                    ? []
                    : walk(join(folder, entry.name))
                : [join(folder, entry.name)]
        );
    for (const root of ['force-app/core', 'force-app/portal']) {
        for (const file of walk(root)) {
            assert.ok(!readFileSync(file, 'latin1').includes(SEED_CLASS), `${file} names ${SEED_CLASS}`);
        }
    }
});

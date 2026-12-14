// Shared helpers for the GRP regression scripts (GRP-010, the groups catch-up). Not a spec: the
// Playwright projects run only <CARD-ID>.spec.ts files, and the regression check lists only those.
//
// How the GRP scripts meet their Givens (tests/regression/README.md):
// - Staff calls go through the Console's Apex REST resource (console/groups/<operation>) as the named
//   persona (asPersona). "A coordinator" is Casey Coordinator; "a user with none of the Admin,
//   Coordinator, or ChapterCoordinator permission set groups" is Una Unlisted.
// - Groups and their members are made through the card's own operations (saveGroup, addMembers) as
//   Casey. People are Contacts Casey saves through the REST API, so Casey owns and sees them; their
//   emails are unique to the run, so a rerun never meets an earlier run's people.
// - Records the Groups service only reads (Waiver Signatures, Time Entries, Team Day Requests made
//   "by the factory", Closed Dates, Accounts with a matching rate) are saved straight to the records
//   by the org admin, as INT-010 does for records its card does not own.
// - Portal calls go through the real portal site: guest posts with no session, and portalSession
//   (PLT-012) signs a volunteer in through the sign-in double, so no email is sent.
// - Budgets ("stays within 3 SOQL queries") and the 100- and 200-record bulk cases run as the org
//   admin in anonymous Apex that ends by throwing, so nothing it made is kept and no email is sent;
//   the measurements come back in the debug log.
//
// Nothing here prints a session, a username, an org Id, or an org address.

import { execFile } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { promisify } from 'node:util';
import type { APIResponse } from '@playwright/test';
import { orgAlias, type OrgApi } from '../../../journeys/lib/org-auth.ts';
import { apexRest, expect, type PersonaSession } from '../../lib/fixtures.ts';
import { errorLabel } from '../../lib/labels.ts';
import { portalSession, type Guest } from '../../lib/portalSession.ts';

const run = promisify(execFile);

/** Unique to this run: emails and names never meet an earlier run's. */
export const RUN = Date.now().toString(36);
let serial = 0;

/** An email address unique to this run. */
export function email(name: string): string {
    serial += 1;
    return `${name.toLowerCase().replace(/[^a-z0-9]+/g, '.')}.${RUN}.${serial}@example.org`;
}

/** A date as YYYY-MM-DD, some days from today (negative for the past), in the runner's time zone. */
export function daysFromToday(days: number): string {
    const day = new Date();
    day.setDate(day.getDate() + days);
    return isoDate(day);
}

/** The birthdate of someone who turned this many years old today. */
export function yearsAgo(years: number): string {
    const day = new Date();
    day.setFullYear(day.getFullYear() - years);
    return isoDate(day);
}

function isoDate(day: Date): string {
    const month = String(day.getMonth() + 1).padStart(2, '0');
    const date = String(day.getDate()).padStart(2, '0');
    return `${day.getFullYear()}-${month}-${date}`;
}

// Duplicate rules would refuse a second "Maria Rivera" from an earlier run.
const ALLOW_DUPLICATES = { 'Sforce-Duplicate-Rule-Header': 'allowSave=true' };

/** Runs a SOQL query through the REST API. */
export async function query<T>(api: OrgApi, soql: string): Promise<T[]> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/query`, { params: { q: soql } });
    const text = await response.text();
    expect(response.status(), text.slice(0, 300)).toBe(200);
    return (JSON.parse(text) as { records: T[] }).records;
}

/** Counts the rows of a SOQL COUNT() query. */
export async function count(api: OrgApi, soql: string): Promise<number> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/query`, { params: { q: soql } });
    const text = await response.text();
    expect(response.status(), text.slice(0, 300)).toBe(200);
    return (JSON.parse(text) as { totalSize: number }).totalSize;
}

/** Saves one record and returns its Id. */
export async function create(api: OrgApi, sobject: string, fields: Record<string, unknown>): Promise<string> {
    const response = await api.request.post(`/services/data/v${api.apiVersion}/sobjects/${sobject}`, {
        data: fields,
        headers: ALLOW_DUPLICATES
    });
    const text = await response.text();
    expect(response.status(), `${sobject}: ${text.slice(0, 300)}`).toBe(201);
    return (JSON.parse(text) as { id: string }).id;
}

/** Saves up to 200 records of one object in one call and returns their Ids, in order. */
export async function createMany(
    api: OrgApi,
    sobject: string,
    rows: Array<Record<string, unknown>>
): Promise<string[]> {
    const ids: string[] = [];
    for (let start = 0; start < rows.length; start += 200) {
        const records = rows.slice(start, start + 200).map((row) => ({ attributes: { type: sobject }, ...row }));
        const response = await api.request.post(`/services/data/v${api.apiVersion}/composite/sobjects`, {
            data: { allOrNone: true, records },
            headers: ALLOW_DUPLICATES
        });
        const text = await response.text();
        expect(response.status(), `${sobject}: ${text.slice(0, 300)}`).toBe(200);
        const results = JSON.parse(text) as Array<{ id: string; success: boolean; errors: unknown[] }>;
        for (const result of results) {
            expect(result.success, `${sobject}: ${JSON.stringify(result.errors).slice(0, 300)}`).toBe(true);
            ids.push(result.id);
        }
    }
    return ids;
}

/** Changes one record. */
export async function update(api: OrgApi, sobject: string, id: string, fields: Record<string, unknown>): Promise<void> {
    const response = await api.request.patch(`/services/data/v${api.apiVersion}/sobjects/${sobject}/${id}`, {
        data: fields,
        headers: ALLOW_DUPLICATES
    });
    expect(response.status(), (await response.text()).slice(0, 300)).toBe(204);
}

/** Deletes one record. */
export async function remove(api: OrgApi, sobject: string, id: string): Promise<void> {
    const response = await api.request.delete(`/services/data/v${api.apiVersion}/sobjects/${sobject}/${id}`);
    expect(response.status(), (await response.text()).slice(0, 300)).toBe(204);
}

/** Calls a Groups staff operation through the Console's Apex REST resource, as a persona. */
export async function staff(persona: PersonaSession, operation: string, body: object): Promise<APIResponse> {
    return persona.api.request.post(apexRest(`console/groups/${operation}`), { data: body });
}

/** The JSON answer of a call that must succeed. */
export async function ok<T>(response: APIResponse): Promise<T> {
    const text = await response.text();
    expect(response.status(), text.slice(0, 400)).toBe(200);
    return JSON.parse(text) as T;
}

/** A labeled refusal: exactly labelKey and message, the message from score/labels. */
export async function expectRefused(response: APIResponse, status: number | null, labelKey: string): Promise<void> {
    const text = await response.text();
    if (status !== null) {
        expect(response.status(), text.slice(0, 300)).toBe(status);
    } else {
        expect(response.status(), text.slice(0, 300)).toBeGreaterThanOrEqual(400);
    }
    expect(JSON.parse(text)).toEqual({ labelKey, message: errorLabel(labelKey) });
}

/**
 * A staff user without the Portwood groups refused: either Portwood's labeled Not Authorized answer,
 * or the platform's own refusal when the user has no access to the Apex REST class at all. Either way
 * the service never runs.
 */
export async function expectStaffRefused(response: APIResponse): Promise<void> {
    const text = await response.text();
    expect([401, 403, 404], text.slice(0, 300)).toContain(response.status());
    if (response.status() === 401) {
        expect(JSON.parse(text)).toEqual({
            labelKey: 'PW_Error_Not_Authorized',
            message: errorLabel('PW_Error_Not_Authorized')
        });
    }
}

/**
 * Runs anonymous Apex as the org admin and rolls all of it back: the code ends by throwing, so no
 * record, email, or queued job it made is kept. The code fills `out` (a Map<String, Object>) to hand
 * back JSON.
 */
export async function apexRolledBack<T>(code: string): Promise<T> {
    const script = [
        'Map<String, Object> out = new Map<String, Object>();',
        code,
        "System.debug(LoggingLevel.ERROR, 'PWRESULT ' + JSON.serialize(out));",
        "throw new IllegalArgumentException('PWROLLBACK');"
    ].join('\n');
    const folder = mkdtempSync(join(tmpdir(), 'pw-grp-'));
    let output: string;
    try {
        const file = join(folder, 'run.apex');
        writeFileSync(file, script);
        ({ stdout: output } = await run('sf', ['apex', 'run', '--file', file, '--target-org', orgAlias(), '--json'], {
            maxBuffer: 64 * 1024 * 1024,
            env: { ...process.env, FORCE_COLOR: '0', NO_COLOR: '1', SF_DISABLE_TELEMETRY: 'true' }
        }).catch((error: { stdout?: string }) => ({ stdout: error.stdout ?? '' })));
    } finally {
        rmSync(folder, { recursive: true, force: true });
    }
    const parsed = JSON.parse(output.slice(output.indexOf('{'))) as {
        result?: { compileProblem?: string; exceptionMessage?: string; logs?: string };
        data?: { compileProblem?: string; exceptionMessage?: string; logs?: string };
    };
    const answer = parsed.data ?? parsed.result;
    const logs = answer?.logs ?? '';
    const line = logs.split('\n').find((row) => row.includes('|PWRESULT '));
    if (!line) {
        const reason = answer?.compileProblem || answer?.exceptionMessage || 'no result';
        throw new Error(`The rolled-back Apex failed: ${reason.slice(0, 400)}`);
    }
    return JSON.parse(line.slice(line.indexOf('|PWRESULT ') + '|PWRESULT '.length)) as T;
}

/**
 * Apex that measures one call: wraps `call` with the governor counters and puts soql, dml, and cpu
 * in `out`. Run it inside apexRolledBack.
 */
export function measured(call: string): string {
    return [
        'Integer pwSoql = Limits.getQueries(); Integer pwDml = Limits.getDmlStatements(); Integer pwCpu = Limits.getCpuTime(); Integer pwRows = Limits.getQueryRows();',
        call,
        "out.put('soql', Limits.getQueries() - pwSoql); out.put('dml', Limits.getDmlStatements() - pwDml); out.put('cpu', Limits.getCpuTime() - pwCpu); out.put('rows', Limits.getQueryRows() - pwRows);"
    ].join('\n');
}

/** The governor counts measured() hands back. */
export interface Budget {
    soql: number;
    dml: number;
    cpu: number;
    rows: number;
}

/** Checks a measured call against the scenario's budget. */
export function expectWithin(used: Budget, limit: { soql: number; dml: number; cpu?: number; rows?: number }): void {
    expect(used.soql, 'SOQL queries').toBeLessThanOrEqual(limit.soql);
    expect(used.dml, 'DML statements').toBeLessThanOrEqual(limit.dml);
    if (limit.cpu !== undefined) {
        expect(used.cpu, 'CPU ms').toBeLessThanOrEqual(limit.cpu);
    }
    if (limit.rows !== undefined) {
        expect(used.rows, 'query rows').toBeLessThanOrEqual(limit.rows);
    }
}

/** Apex for a portal identity, the way PW_IdentityResolver resolves a magic link session. */
export function identityApex(contactId: string): string {
    return `new PW_Identity('${contactId}', PW_Identity.MODE_MAGIC_LINK, null)`;
}

/** Someone to save as a Contact. */
export interface PersonFields {
    birthdate?: string;
    guardianId?: string;
    managesHousehold?: boolean;
    accountId?: string;
    hoursThisYear?: number;
    noEmail?: boolean;
}

/** Saves a person as a Contact (as the given user, who then owns and sees them) and returns the Id. */
export async function person(api: OrgApi, fullName: string, fields: PersonFields = {}): Promise<string> {
    const [firstName, ...rest] = fullName.split(' ');
    const record: Record<string, unknown> = {
        FirstName: firstName,
        LastName: rest.join(' '),
        Email: fields.noEmail ? null : email(fullName)
    };
    if (fields.birthdate) record.Birthdate = fields.birthdate;
    if (fields.guardianId) record.PW_Guardian__c = fields.guardianId;
    if (fields.managesHousehold) record.PW_Manages_Household__c = true;
    if (fields.accountId) record.AccountId = fields.accountId;
    if (fields.hoursThisYear !== undefined) record.PW_Hours_This_Year__c = fields.hoursThisYear;
    return create(api, 'Contact', record);
}

/** GroupView. */
export interface GroupView {
    groupId: string;
    name: string;
    kind: string;
    leaderName: string | null;
    memberCount: number;
    hoursThisYear: number;
    accountId?: string | null;
}

/** GroupMemberView. */
export interface MemberView {
    memberId: string;
    contactId: string;
    name: string;
    role: string;
    minor: boolean;
    waiverCurrent: boolean;
}

/** MyGroup and GroupDetail. */
export interface GroupDetail {
    details: GroupView;
    members: MemberView[];
}

/** MemberInput. */
export interface MemberInput {
    contactId?: string;
    firstName?: string;
    lastName?: string;
    email?: string;
    birthdate?: string;
    role: string;
}

/** Saves a group through Groups.saveGroup as a staff persona. */
export async function saveGroup(
    persona: PersonaSession,
    name: string,
    kind: string,
    leaderContactId?: string,
    extra: Record<string, unknown> = {}
): Promise<GroupView> {
    const draft: Record<string, unknown> = { name, kind, ...extra };
    if (leaderContactId) draft.leaderContactId = leaderContactId;
    return ok<GroupView>(await staff(persona, 'saveGroup', { draft }));
}

/** Adds people through Groups.addMembers as a staff persona. */
export async function addMembers(
    persona: PersonaSession,
    groupId: string,
    members: MemberInput[]
): Promise<MemberView[]> {
    return ok<MemberView[]>(await staff(persona, 'addMembers', { groupId, members }));
}

/** A Group Member row. */
export interface MemberRow {
    Id: string;
    PW_Contact__c: string;
    PW_Member_Type__c: string;
    PW_Joined_On__c: string | null;
}

/** The Group Members of a group, read as the given user. */
export async function membersOf(api: OrgApi, groupId: string): Promise<MemberRow[]> {
    return query<MemberRow>(
        api,
        'SELECT Id, PW_Contact__c, PW_Member_Type__c, PW_Joined_On__c FROM PW_Group_Member__c ' +
            `WHERE PW_Volunteer_Group__c = '${groupId}' ORDER BY CreatedDate, Id`
    );
}

/** The Valid Waiver Signature that makes a person's waiver current, saved by the admin. */
export async function currentWaiver(admin: OrgApi, contactId: string): Promise<void> {
    const templates = await query<{ Id: string }>(admin, 'SELECT Id FROM PW_Waiver_Template__c LIMIT 1');
    const templateId =
        templates[0]?.Id ?? (await create(admin, 'PW_Waiver_Template__c', { Name: `GRP regression waiver ${RUN}` }));
    await create(admin, 'PW_Waiver_Acceptance__c', {
        PW_Contact__c: contactId,
        PW_Waiver_Template__c: templateId,
        PW_Status__c: 'Valid',
        PW_Expires_On__c: daysFromToday(300)
    });
}

/** A portal call made with one kind of bad session. */
export interface BadSession {
    readonly label: string;
    post(path: string, body?: object): Promise<APIResponse>;
}

/** The newest Portal Session of a volunteer, read by the admin. */
async function newestSession(admin: OrgApi, contactId: string): Promise<string> {
    const [row] = await query<{ Id: string }>(
        admin,
        `SELECT Id FROM PW_Portal_Session__c WHERE PW_Contact__c = '${contactId}' ORDER BY CreatedDate DESC, Id DESC LIMIT 1`
    );
    expect(row, 'the new portal session').toBeTruthy();
    return row.Id;
}

/**
 * The sessions every signed-in operation must refuse: none, blank, the volunteer's expired session,
 * their revoked (signed out) session, a forged key, and a session without the self scope (a kiosk
 * session). The expired and kiosk sessions are real sessions the admin then changes; no key is read.
 */
export async function badSessions(guest: Guest, admin: OrgApi, contactId: string): Promise<BadSession[]> {
    const revoked = await portalSession(guest, contactId);
    await revoked.signOut();
    const expired = await portalSession(guest, contactId);
    await update(admin, 'PW_Portal_Session__c', await newestSession(admin, contactId), {
        PW_Expires_At__c: new Date(Date.now() - 3_600_000).toISOString()
    });
    const kiosk = await portalSession(guest, contactId);
    await update(admin, 'PW_Portal_Session__c', await newestSession(admin, contactId), { PW_Mode__c: 'Kiosk' });
    const forged = `${'A'.repeat(20)}${RUN}${'b'.repeat(20)}`;
    return [
        { label: 'none', post: (path, body = {}) => guest.post(path, body) },
        { label: 'blank', post: (path, body = {}) => guest.post(path, { ...body, session: '' }) },
        { label: "the volunteer's expired session", post: expired.post },
        { label: "the volunteer's revoked session", post: revoked.post },
        { label: 'a forged session key', post: (path, body = {}) => guest.post(path, { ...body, session: forged }) },
        { label: 'a session without the self scope', post: kiosk.post }
    ];
}

// Team days (GRP-002, GRP-005, GRP-009).

export interface TeamDayView {
    requestId: string;
    companyName: string;
    contactName: string | null;
    contactEmail: string | null;
    headcount: number;
    earliestDate: string | null;
    latestDate: string | null;
    interests: string | null;
    status: string;
    eventId: string | null;
    closedDays: Array<{ closedOn: string; reason: string | null }>;
}

export interface PartnerRow {
    accountId: string;
    companyName: string;
    volunteers: number;
    hours: number;
    matchingRate: number;
    matchingAmount: number;
}

export function company(name: string): string {
    return `${name} ${RUN}`;
}

export function thisMonth(): { startDate: string; endDate: string } {
    const now = new Date();
    const first = new Date(now.getFullYear(), now.getMonth(), 1);
    const last = new Date(now.getFullYear(), now.getMonth() + 1, 0);
    const iso = (day: Date) =>
        `${day.getFullYear()}-${String(day.getMonth() + 1).padStart(2, '0')}-${String(day.getDate()).padStart(2, '0')}`;
    return { startDate: iso(first), endDate: iso(last) };
}

export function thisYear(): { startDate: string; endDate: string } {
    const year = new Date().getFullYear();
    return { startDate: `${year}-01-01`, endDate: `${year}-12-31` };
}

/** A Team Day Request saved straight to the record by the admin ("made by the factory"). */
export async function teamDayRequest(
    admin: OrgApi,
    companyName: string,
    status = 'New',
    extra: Record<string, unknown> = {}
): Promise<string> {
    return create(admin, 'PW_Team_Day_Request__c', {
        PW_Company_Name__c: companyName,
        PW_Requester_Name__c: 'Pat Morgan',
        PW_Requester_Email__c: email('pat.morgan'),
        PW_Headcount__c: 12,
        PW_Earliest_Date__c: daysFromToday(30),
        PW_Latest_Date__c: daysFromToday(37),
        PW_Status__c: status,
        ...extra
    });
}

/** An Active program with one role, saved by the admin. */
export async function programWithRole(admin: OrgApi, name: string, role: string) {
    const programId = await create(admin, 'PW_Program__c', { Name: company(name), PW_Status__c: 'Active' });
    const roleId = await create(admin, 'PW_Role__c', { Name: role, PW_Program__c: programId });
    return { programId, roleId };
}

/** A corporate partner Account with volunteers and their Time Entries, saved by the admin. */
export async function partner(
    admin: OrgApi,
    name: string,
    rate: number,
    hours: Array<[number, string]>,
    cap?: number
): Promise<string> {
    const accountId = await create(admin, 'Account', {
        Name: name,
        PW_Is_Corporate_Partner__c: true,
        PW_Matching_Rate__c: rate,
        ...(cap === undefined ? {} : { PW_Annual_Match_Cap__c: cap })
    });
    const people = new Map<number, string>();
    for (const [index, [amount, status]] of hours.entries()) {
        const who = Math.min(index, hours.filter(([, s]) => s === 'Approved').length - 1);
        if (!people.has(who)) {
            people.set(who, await person(admin, `Partner Volunteer${who}`, { accountId }));
        }
        await create(admin, 'PW_Time_Entry__c', {
            PW_Contact__c: people.get(who),
            PW_Date__c: daysFromToday(0),
            PW_Hours__c: amount,
            PW_Status__c: status
        });
    }
    return accountId;
}

/** New people for addMembers: adults with names unique to the run. */
export function newAdults(count: number, lastName: string): MemberInput[] {
    return Array.from({ length: count }, (_, i) => ({
        firstName: `Person${i}`,
        lastName: `${lastName} ${RUN}`,
        birthdate: yearsAgo(30 + (i % 30)),
        role: 'Member'
    }));
}

/** Apex that inserts Contacts (duplicates allowed) into a list named `people`. */
export function apexPeople(count: number, lastName: string, extra = ''): string {
    return [
        'Database.DMLOptions dupes = new Database.DMLOptions(); dupes.DuplicateRuleHeader.allowSave = true;',
        'List<Contact> people = new List<Contact>();',
        `for (Integer i = 0; i < ${count}; i++) { people.add(new Contact(FirstName = 'P' + i, LastName = '${lastName} ${RUN}', Birthdate = Date.today().addYears(-30)${extra})); }`,
        'Database.insert(people, dupes);'
    ].join('\n');
}

// Service requirements (GRP-003, GRP-006, GRP-008).

/** ServiceRequirementView. */
export interface RequirementView {
    requirementId: string;
    contactId: string;
    contactName: string;
    kind: string;
    targetHours: number;
    hoursDone: number;
    dueDate: string | null;
    status: string;
    pace: string | null;
    letterReady: boolean;
    letter?: unknown;
}

/** Saves a requirement through saveServiceRequirement as a coordinator. */
export async function requirement(
    casey: PersonaSession,
    contactId: string,
    kind: string,
    targetHours: number,
    dueDate: string = daysFromToday(60)
): Promise<RequirementView> {
    return ok<RequirementView>(
        await staff(casey, 'saveServiceRequirement', { draft: { contactId, kind, targetHours, dueDate } })
    );
}

/** Time Entries tied to a requirement, saved by the admin. */
export async function hours(admin: OrgApi, view: RequirementView, entries: Array<[number, string]>): Promise<void> {
    for (const [amount, status] of entries) {
        await create(admin, 'PW_Time_Entry__c', {
            PW_Contact__c: view.contactId,
            PW_Service_Requirement__c: view.requirementId,
            PW_Date__c: daysFromToday(-1),
            PW_Hours__c: amount,
            PW_Status__c: status
        });
    }
}

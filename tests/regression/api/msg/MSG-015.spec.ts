// Regression script for MSG-015 (API, through the Apex REST resources): Send every Portwood email from the Sender Address, and show a send that fails later.
// Skeleton written by tools/generators/regression from the @card:MSG-015 scenarios in
// score/acceptance/msg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).
//
// A scratch org cannot hold a verified organization-wide address without mailing a real inbox, so
// these scripts check the sender choice through the org's own Apex tests (run synchronously through
// the Tooling API, as the org runs them) and check the real sign-in path with Sender Address blank,
// the scratch default. scripts/probes/sender-address.ts checks a verified address once one exists.
// Not covered yet: the site guest and the Automated Process user sending from a verified address.

import { test, expect } from '../../lib/fixtures.ts';
import { portalSession } from '../../lib/portalSession.ts';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';

interface Failure {
    name: string;
    methodName: string;
}

interface RunResult {
    numTestsRun: number;
    numFailures: number;
    failures: Failure[];
}

/** Runs Apex test methods in the org and expects every one to pass. */
async function expectApexPasses(api: OrgApi, className: string, methods: string[]): Promise<void> {
    const response = await api.request.post(`/services/data/v${api.apiVersion}/tooling/runTestsSynchronous`, {
        data: { tests: [{ className, testMethods: methods }] },
        timeout: 600_000
    });
    expect(response.status()).toBe(200);
    const result = (await response.json()) as RunResult;
    expect(result.failures.map((failure) => `${failure.name}.${failure.methodName}`)).toEqual([]);
    expect(result.numTestsRun).toBe(methods.length);
}

async function senderAddress(api: OrgApi): Promise<string | null> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/query`, {
        params: { q: "SELECT PW_Sender_Email__c FROM PW_Settings__mdt WHERE DeveloperName = 'Default'" }
    });
    expect(response.status()).toBe(200);
    const rows = ((await response.json()) as { records: { PW_Sender_Email__c: string | null }[] }).records;
    return rows[0]?.PW_Sender_Email__c ?? null;
}

async function activeVolunteer(api: OrgApi): Promise<string> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/query`, {
        params: {
            q:
                "SELECT Id FROM Contact WHERE PW_Volunteer_Status__c = 'Active' AND Email LIKE '%@example.org' " +
                'ORDER BY CreatedDate, Id LIMIT 1'
        }
    });
    const rows = ((await response.json()) as { records: { Id: string }[] }).records;
    expect(rows.length, 'the sample data has an active volunteer').toBe(1);
    return rows[0].Id;
}

test.describe('MSG-015 Send every Portwood email from the Sender Address, and show a send that fails later', () => {
    test(
        'Every Portwood email goes from the Sender Address @card:MSG-015',
        { tag: '@api' },
        async ({ orgApi, guest }) => {
            // Tags: @card:MSG-015 @api @security
            // Given Sender Address in Portwood Settings is the verified organization-wide address "volunteer@example.org"
            // When a volunteer asks for a sign-in email, auto-approve sends a welcome email, and a coordinator replies to a volunteer
            // Then each email goes from "volunteer@example.org"
            await expectApexPasses(orgApi, 'PW_EmailOutletSenderTest', [
                'signInEmailGoesFromTheSenderAddress',
                'heldEmailGoesFromTheSenderAddressInsteadOfTheOrgName',
                'aStaffReplyGoesFromTheSenderAddress'
            ]);
            // And with Sender Address blank the same emails go from the Salesforce default, and auto-approve still waits for a Sender Address
            await expectApexPasses(orgApi, 'PW_EmailOutletSenderTest', [
                'aBlankSenderAddressLeavesTheDefaultAndTheOrgName'
            ]);
            expect(await senderAddress(orgApi), 'a scratch org starts with Sender Address blank').toBeNull();
            const session = await portalSession(guest, await activeVolunteer(orgApi));
            expect((await session.post('portal-identity/whoAmI')).status()).toBe(200);
            await session.signOut();
        }
    );

    test(
        'A Sender Address that is no longer set up still sends, and says so once a day @card:MSG-015',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:MSG-015 @api
            // Given Sender Address is "old@example.org", which is no longer an organization-wide address
            // When two sign-in emails are sent the same day
            // Then both go from the Salesforce default
            // And PW_ErrorLog has one warning about Sender Address, with no recipient, subject, or body
            await expectApexPasses(orgApi, 'PW_EmailOutletSenderTest', [
                'aStaleSenderAddressStillSendsAndWarnsOnceADay',
                'theRealAddressBookTakesOnlyAVerifiedAddress'
            ]);
        }
    );

    test(
        'A send that fails after the save is logged once and shows on the Message @card:MSG-015',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:MSG-015 @api
            // Given 200 Queued Messages, 3 of them to addresses Salesforce refuses
            // When the held-send job releases them
            // Then 197 Messages are Sent and 3 are Failed with Error Detail
            // And PW_ErrorLog has one entry with the count and Salesforce's status codes
            // And when the job's work throws an unexpected error, its Messages are Failed with Error Detail and logged once, not left Queued
            await expectApexPasses(orgApi, 'PW_HeldSendJobFailureTest', [
                'aReleaseWithRefusalsSavesEachOutcomeAndLogsOnce',
                'aReleaseWithNoRefusalsLogsNothing',
                'anUnexpectedErrorLeavesTheMessagesFailedAndLoggedOnce',
                'aJobThatFinishedLeavesItsMessagesAlone',
                'aFailedMessageIsNotSentAgainByTheNextRelease'
            ]);
        }
    );
});

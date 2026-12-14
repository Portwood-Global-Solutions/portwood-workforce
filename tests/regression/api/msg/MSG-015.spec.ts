// Regression script for MSG-015 (API, through the Apex REST resources): Send every Portwood email from the Sender Address, and show a send that fails later.
// Skeleton written by tools/generators/regression from the @card:MSG-015 scenarios in
// score/acceptance/msg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MSG-015 Send every Portwood email from the Sender Address, and show a send that fails later', () => {
    test.fixme('Every Portwood email goes from the Sender Address @card:MSG-015', { tag: '@api' }, async () => {
        // Tags: @card:MSG-015 @api @security
        // Given Sender Address in Portwood Settings is the verified organization-wide address "volunteer@example.org"
        // When a volunteer asks for a sign-in email, auto-approve sends a welcome email, and a coordinator replies to a volunteer
        // Then each email goes from "volunteer@example.org"
        // And with Sender Address blank the same emails go from the Salesforce default, and auto-approve still waits for a Sender Address
    });

    test.fixme(
        'A Sender Address that is no longer set up still sends, and says so once a day @card:MSG-015',
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-015 @api
            // Given Sender Address is "old@example.org", which is no longer an organization-wide address
            // When two sign-in emails are sent the same day
            // Then both go from the Salesforce default
            // And PW_ErrorLog has one warning about Sender Address, with no recipient, subject, or body
        }
    );

    test.fixme(
        'A send that fails after the save is logged once and shows on the Message @card:MSG-015',
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-015 @api
            // Given 200 Queued Messages, 3 of them to addresses Salesforce refuses
            // When the held-send job releases them
            // Then 197 Messages are Sent and 3 are Failed with Error Detail
            // And PW_ErrorLog has one entry with the count and Salesforce's status codes
            // And when the job's work throws an unexpected error, its Messages are Failed with Error Detail and logged once, not left Queued
        }
    );
});

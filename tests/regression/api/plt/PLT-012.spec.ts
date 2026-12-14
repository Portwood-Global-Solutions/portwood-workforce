// Regression script for PLT-012 (API, through the Apex REST resources): Regression helpers: staff personas, sign-in as a named user, and portal sessions.
// Skeleton written by tools/generators/regression from the @card:PLT-012 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { orgAlias } from '../../../journeys/lib/org-auth.ts';
import { apexRest, expect, test } from '../../lib/fixtures.ts';
import { errorLabel } from '../../lib/labels.ts';
import { DEFAULT_PERSONAS, PERSONAS, PERSONA_DEPARTMENT, ensurePersonas, persona } from '../../lib/personas.ts';
import { portalSession } from '../../lib/portalSession.ts';

// Filled in by PLT-012. The runner makes DEFAULT_PERSONAS before the scripts run; the others are made
// on first use, because a scratch org has 5 Salesforce licenses (tests/regression/README.md).

interface UserRow {
    Id: string;
    Name: string;
    IsActive: boolean;
    PermissionSetAssignments: { records: Array<{ PermissionSetGroup: { DeveloperName: string } | null }> } | null;
}

test.describe('PLT-012 Regression helpers: staff personas, sign-in as a named user, and portal sessions', () => {
    test.describe.configure({ mode: 'serial' });

    test(
        'The regression runner makes a staff user for each persona @card:PLT-012',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:PLT-012 @api
            // Given a fresh scratch org with Portwood deployed
            // When the regression runner prepares the org
            // Then there is one active Standard user for each persona, "Sam Safety", "Casey Coordinator", "Adrian Admin", "Erin Events", "Lee Lead", and "Chris Chapter"
            // And each has exactly its own Portwood permission set group
            // And a second run makes no new users
            test.setTimeout(900_000);
            const personaUsers = async (): Promise<UserRow[]> => {
                const soql =
                    'SELECT Id, Name, IsActive, Profile.UserType, (SELECT PermissionSetGroup.DeveloperName FROM ' +
                    `PermissionSetAssignments) FROM User WHERE Department = '${PERSONA_DEPARTMENT}' ORDER BY Name`;
                const response = await orgApi.request.get(`/services/data/v${orgApi.apiVersion}/query`, {
                    params: { q: soql }
                });
                expect(response.status()).toBe(200);
                return ((await response.json()) as { records: UserRow[] }).records;
            };
            const groupsOf = (user: UserRow): string[] =>
                (user.PermissionSetAssignments?.records ?? [])
                    .map((row) => row.PermissionSetGroup?.DeveloperName)
                    .filter((name): name is string => !!name && name.startsWith('PW_'));

            // Every persona in turn: the scenario's six and Una Unlisted. Each made or reused has one user
            // with exactly its own group, and no persona ever has two users.
            for (const item of PERSONAS) {
                const result = ensurePersonas(orgAlias(), { names: [item.name] });
                const users = (await personaUsers()).filter((user) => user.Name === item.name);
                expect(users.length, item.name).toBe(1);
                expect(users[0].IsActive, item.name).toBe(true);
                expect(groupsOf(users[0]), item.name).toEqual(item.group ? [item.group] : []);
                expect(result.users[0].userId === users[0].Id, item.name).toBe(true);
            }

            // Back to the runner's set, then a second run makes no new users.
            ensurePersonas(orgAlias(), { names: DEFAULT_PERSONAS });
            const before = await personaUsers();
            const again = ensurePersonas(orgAlias(), { names: DEFAULT_PERSONAS });
            expect(again.created).toEqual([]);
            expect(again.reused.sort()).toEqual([...DEFAULT_PERSONAS].sort());
            const after = await personaUsers();
            const ids = (rows: UserRow[]): string => rows.map((user) => user.Id).join(',');
            expect(ids(after) === ids(before), 'the second run kept the same users').toBe(true);
            for (const name of DEFAULT_PERSONAS) {
                const user = after.find((row) => row.Name === name);
                expect(user?.IsActive, name).toBe(true);
                expect(groupsOf(user as UserRow), name).toEqual(persona(name).group ? [persona(name).group] : []);
            }
        }
    );

    test('A regression script acts as a named persona @card:PLT-012', { tag: '@api' }, async ({ asPersona }) => {
        // Tags: @card:PLT-012 @api
        // Given the persona users exist
        // When a script asks for "Casey Coordinator"
        // Then its requests run as that user, and a call only an admin may make is refused with "PW_Error_Not_Authorized"
        // And no username, session, or code appears in the report or the console
        await expect(asPersona('Pat Nobody')).rejects.toThrow('"Pat Nobody" is not a regression persona');
        const casey = await asPersona('Casey Coordinator');
        const me = await casey.api.request.get(`/services/data/v${casey.api.apiVersion}/chatter/users/me`);
        expect(me.status()).toBe(200);
        // Only the name and Id are kept: the rest of the answer holds the username.
        const { id, name } = (await me.json()) as { id: string; name: string };
        expect(name).toBe('Casey Coordinator');
        expect((await casey.userId()) === id, 'userId() is the signed-in user').toBe(true);

        // Picking a provider adapter is for Portwood admins only (ProviderSlots.configureSlot, PRV-001).
        const refused = await casey.api.request.post(apexRest('console/provider-slots/configureSlot'), {
            data: { input: { slot: 'Payment', adapterKind: 'Manual', adapterName: null, giveUrl: null } }
        });
        const text = await refused.text();
        expect(refused.status(), text.slice(0, 300)).toBe(401);
        expect(JSON.parse(text)).toEqual({
            labelKey: 'PW_Error_Not_Authorized',
            message: errorLabel('PW_Error_Not_Authorized')
        });

        // What the helper shows a script holds no username, session, or address (the session stays inside
        // the request context). Checked as a yes/no, so a failure never prints the value into the report.
        const shown = JSON.stringify({
            name: casey.name,
            instance: casey.api.instanceUrl,
            version: casey.api.apiVersion,
            id: await casey.userId()
        });
        expect(/@|Bearer|00D[a-zA-Z0-9]{12}|!/.test(shown), 'the persona session shows a secret').toBe(false);
        expect(Object.keys(casey).sort()).toEqual(['api', 'name', 'page', 'userId']);
    });

    test(
        'A regression script gets a portal session from a magic link @card:PLT-012',
        { tag: '@api' },
        async ({ orgApi, guest }) => {
            // Tags: @card:PLT-012 @api @guest
            // Given a volunteer "Ava Reed" with an email address
            // When a script asks for a portal session for "Ava Reed"
            // Then it signs in through the magic link, reading the code from the test Messaging double, never from email
            // And portwood/v1 calls made with that session act for "Ava Reed" only
            const people = await orgApi.request.get(`/services/data/v${orgApi.apiVersion}/query`, {
                params: {
                    q:
                        "SELECT Id, FirstName, LastName FROM Contact WHERE PW_Volunteer_Status__c = 'Active' " +
                        'AND Email != null ORDER BY CreatedDate, Id LIMIT 1'
                }
            });
            const [ava] = (
                (await people.json()) as {
                    records: Array<{ Id: string; FirstName: string; LastName: string }>;
                }
            ).records;
            expect(ava, 'the sample data has active volunteers with email').toBeTruthy();
            const limits = async (): Promise<number> => {
                const response = await orgApi.request.get(`/services/data/v${orgApi.apiVersion}/limits`);
                return ((await response.json()) as { SingleEmail: { Remaining: number } }).SingleEmail.Remaining;
            };
            const emailsBefore = await limits();

            const session = await portalSession(guest, ava.Id);
            const who = await session.post('portal-identity/whoAmI');
            expect(who.status(), (await who.text()).slice(0, 300)).toBe(200);
            expect(await who.json()).toMatchObject({ firstName: ava.FirstName, lastName: ava.LastName });

            // The same call with no session, or a made-up one, is refused.
            for (const body of [{}, { session: 'not-a-session-0000000000000000000000000000' }]) {
                const refused = await guest.post('portal-identity/whoAmI', body);
                expect(refused.status()).toBe(401);
                expect((await refused.json()) as object).toEqual({
                    labelKey: 'PW_Error_Not_Authorized',
                    message: errorLabel('PW_Error_Not_Authorized')
                });
            }
            // No email was sent: the double handed the link to the script.
            expect(await limits()).toBe(emailsBefore);
            expect(Object.keys(session).sort()).toEqual(['contactId', 'post', 'signOut']);
            await session.signOut();
            expect((await session.post('portal-identity/whoAmI')).status()).toBe(401);
        }
    );
});

// Regression script for GRP-012 (API, through the Apex REST resources): Groups service: a group hours roll-up the group list reads.
// Skeleton written by tools/generators/regression from the @card:GRP-012 scenarios in
// score/acceptance/grp.feature; filled in by GRP-010, a test writer other than GRP-012's builder.
// recalculateGroupHours is a system operation (no REST resource), so these run as the admin in
// anonymous Apex that is rolled back: the groups and members are made there, the roll-up runs, and
// the results come back in the debug log. See groups.ts beside this file.

import { expect, test } from '../../lib/fixtures.ts';
import { apexPeople, apexRolledBack, expectWithin, measured, RUN, type Budget } from './groups.ts';

test.describe('GRP-012 Groups service: a group hours roll-up the group list reads', () => {
    test("Each night, add up each group's hours from its members @card:GRP-012", { tag: '@api' }, async () => {
        // Tags: @card:GRP-012 @api @op:Groups.recalculateGroupHours @system
        const result = await apexRolledBack<{ acme: number; book: number; first: number; second: number }>(
            [
                // Given a group "Acme Team" whose members have Hours This Year 10, 5.5, and blank
                apexPeople(3, 'Acme'),
                'people[0].PW_Hours_This_Year__c = 10; people[1].PW_Hours_This_Year__c = 5.5; people[2].PW_Hours_This_Year__c = null;',
                'update people;',
                `PW_Volunteer_Group__c acme = new PW_Volunteer_Group__c(Name = 'Acme Team ${RUN}', PW_Group_Type__c = 'Company Team', PW_Active__c = true);`,
                // And a group "Book Club" with no members
                `PW_Volunteer_Group__c book = new PW_Volunteer_Group__c(Name = 'Book Club ${RUN}', PW_Group_Type__c = 'Community Group', PW_Active__c = true);`,
                'insert new List<PW_Volunteer_Group__c>{ acme, book };',
                'List<PW_Group_Member__c> members = new List<PW_Group_Member__c>();',
                "for (Contact c : people) { members.add(new PW_Group_Member__c(PW_Volunteer_Group__c = acme.Id, PW_Contact__c = c.Id, PW_Member_Type__c = 'Member')); }",
                'insert members;',
                // When the nightly PW_GroupHoursRollupJob runs after the Contact hours roll-up
                'List<Id> ids = new List<Id>{ acme.Id, book.Id };',
                "out.put('first', PW_GroupsServices.rollup().recalculateGroupHours(ids));",
                "out.put('second', PW_GroupsServices.rollup().recalculateGroupHours(ids));",
                'Map<Id, PW_Volunteer_Group__c> after = new Map<Id, PW_Volunteer_Group__c>([SELECT Id, PW_Hours_This_Year__c FROM PW_Volunteer_Group__c WHERE Id IN :ids]);',
                "out.put('acme', after.get(acme.Id).PW_Hours_This_Year__c); out.put('book', after.get(book.Id).PW_Hours_This_Year__c == null ? 0 : after.get(book.Id).PW_Hours_This_Year__c);"
            ].join('\n')
        );
        // Then "Acme Team" has Hours This Year 15.5 and "Book Club" has 0
        expect(result.acme).toBe(15.5);
        expect(result.book).toBe(0);
        // And the answer counts only the groups whose Hours This Year changed: Acme, and Book Club only if it
        // was blank before; a second run changes nothing and counts 0
        expect(result.first).toBeGreaterThanOrEqual(1);
        expect(result.first).toBeLessThanOrEqual(2);
        expect(result.second).toBe(0);
    });

    test(
        "The group list reads each group's hours without reading its members @card:GRP-012",
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-012 @api @op:Groups.listGroups @bulk
            // Given 200 active groups with 25 members each (the same 25 people in every group), with Hours This Year added up
            const result = await apexRolledBack<Budget & { ours: number; matches: number }>(
                [
                    apexPeople(25, 'Crowd', ', PW_Hours_This_Year__c = 2'),
                    'List<PW_Volunteer_Group__c> groups = new List<PW_Volunteer_Group__c>();',
                    `for (Integer i = 0; i < 200; i++) { groups.add(new PW_Volunteer_Group__c(Name = 'Crowd ${RUN} ' + String.valueOf(i).leftPad(3, '0'), PW_Group_Type__c = 'Other', PW_Active__c = true)); }`,
                    'insert groups;',
                    'List<PW_Group_Member__c> members = new List<PW_Group_Member__c>();',
                    "for (PW_Volunteer_Group__c g : groups) { for (Contact c : people) { members.add(new PW_Group_Member__c(PW_Volunteer_Group__c = g.Id, PW_Contact__c = c.Id, PW_Member_Type__c = 'Member')); } }",
                    'insert members;',
                    'List<Id> ids = new List<Id>(new Map<Id, PW_Volunteer_Group__c>(groups).keySet());',
                    'PW_GroupsServices.rollup().recalculateGroupHours(ids);',
                    'Map<Id, Decimal> stored = new Map<Id, Decimal>(); for (PW_Volunteer_Group__c g : [SELECT Id, PW_Hours_This_Year__c FROM PW_Volunteer_Group__c WHERE Id IN :ids]) { stored.put(g.Id, g.PW_Hours_This_Year__c); }',
                    // When the coordinator lists groups sorted by Name
                    'List<PW_GroupViewDto> answer;',
                    measured("answer = PW_GroupsServices.directory().listGroups('Name', null);"),
                    'Integer ours = 0; Integer matches = 0;',
                    'for (PW_GroupViewDto v : answer) { if (stored.containsKey(v.groupId)) { ours++; if (v.hoursThisYear == stored.get(v.groupId) && v.hoursThisYear == 50) matches++; } }',
                    "out.put('ours', ours); out.put('matches', matches);"
                ].join('\n')
            );
            // Then each group's hoursThisYear is its Hours This Year (25 members x 2 hours = 50)
            expect(result.ours).toBe(200);
            expect(result.matches).toBe(200);
            // And the call reads no Group Member rows and stays within 2 SOQL queries and 2001 rows
            // (5000 Group Member rows exist for these groups alone, so reading them would pass 2001)
            expectWithin(result, { soql: 2, dml: 0, rows: 2001 });
        }
    );

    test('Add up hours for 200 groups in one call @card:GRP-012', { tag: '@api' }, async () => {
        // Tags: @card:GRP-012 @api @op:Groups.recalculateGroupHours @system @bulk
        // Given 200 groups made by the factory with 5 members each
        const result = await apexRolledBack<Budget & { right: number }>(
            [
                apexPeople(5, 'Five', ', PW_Hours_This_Year__c = 3'),
                'List<PW_Volunteer_Group__c> groups = new List<PW_Volunteer_Group__c>();',
                `for (Integer i = 0; i < 200; i++) { groups.add(new PW_Volunteer_Group__c(Name = 'Five ${RUN} ' + i, PW_Group_Type__c = 'Other', PW_Active__c = true)); }`,
                'insert groups;',
                'List<PW_Group_Member__c> members = new List<PW_Group_Member__c>();',
                "for (PW_Volunteer_Group__c g : groups) { for (Contact c : people) { members.add(new PW_Group_Member__c(PW_Volunteer_Group__c = g.Id, PW_Contact__c = c.Id, PW_Member_Type__c = 'Member')); } }",
                'insert members;',
                'List<Id> ids = new List<Id>(new Map<Id, PW_Volunteer_Group__c>(groups).keySet());',
                // When the group roll-up runs for all 200
                measured('PW_GroupsServices.rollup().recalculateGroupHours(ids);'),
                "out.put('right', [SELECT COUNT() FROM PW_Volunteer_Group__c WHERE Id IN :ids AND PW_Hours_This_Year__c = 15]);"
            ].join('\n')
        );
        // Then every group's Hours This Year is the sum of its members' Hours This Year
        expect(result.right).toBe(200);
        // And the call stays within 2 SOQL queries, 1 DML statement, and 2000 ms of CPU
        expectWithin(result, { soql: 2, dml: 1, cpu: 2000 });
    });

    test('The group roll-up refuses more than 200 groups @card:GRP-012', { tag: '@api' }, async () => {
        // Tags: @card:GRP-012 @api @op:Groups.recalculateGroupHours @system @negative
        const result = await apexRolledBack<{ refused: string | null; changed: number }>(
            [
                'List<PW_Volunteer_Group__c> groups = new List<PW_Volunteer_Group__c>();',
                `for (Integer i = 0; i < 201; i++) { groups.add(new PW_Volunteer_Group__c(Name = 'Over ${RUN} ' + i, PW_Group_Type__c = 'Other', PW_Active__c = true, PW_Hours_This_Year__c = 7)); }`,
                'insert groups;',
                'List<Id> ids = new List<Id>(new Map<Id, PW_Volunteer_Group__c>(groups).keySet());',
                // When the group roll-up runs for 201 group Ids
                "try { PW_GroupsServices.rollup().recalculateGroupHours(ids); out.put('refused', null); } catch (PW_Exception e) { out.put('refused', e.getLabelKey()); }",
                "out.put('changed', [SELECT COUNT() FROM PW_Volunteer_Group__c WHERE Id IN :ids AND PW_Hours_This_Year__c != 7]);"
            ].join('\n')
        );
        // Then the call is refused with "PW_Error_Too_Many"
        expect(result.refused).toBe('PW_Error_Too_Many');
        // And no group changes
        expect(result.changed).toBe(0);
    });
});

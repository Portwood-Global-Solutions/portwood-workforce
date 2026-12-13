// Tests for the portal Network's generated member block (network.ts). Run: npm run test:model

import assert from 'node:assert/strict';
import { dirname, resolve } from 'node:path';
import { describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import { loadModel } from './model.ts';
import { networkMemberSets, withMemberGroups } from './network.ts';
import { validate } from './validate.ts';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');

const NETWORK = [
    '<?xml version="1.0" encoding="UTF-8"?>',
    '<Network xmlns="http://soap.sforce.com/2006/04/metadata">',
    '    <allowInternalUserLogin>false</allowInternalUserLogin>',
    '    <headlessRegistrationTemplate>unfiled$public/X</headlessRegistrationTemplate>',
    '    <networkMemberGroups>',
    '        <permissionSet>PW_Old_Set</permissionSet>',
    '        <profile>admin</profile>',
    '    </networkMemberGroups>',
    '    <networkPageOverrides>',
    '        <changePasswordPageOverrideSetting>Standard</changePasswordPageOverrideSetting>',
    '    </networkPageOverrides>',
    '    <site>PW_Volunteer_Portal</site>',
    '</Network>',
    ''
].join('\n');

describe('withMemberGroups', () => {
    it('replaces the member block with the given permission sets and keeps everything else', () => {
        const out = withMemberGroups(NETWORK, ['PW_Portal_Member']);
        assert.match(
            out,
            /<networkMemberGroups>\n.*GENERATED.*\n {8}<permissionSet>PW_Portal_Member<\/permissionSet>\n {4}<\/networkMemberGroups>/
        );
        assert.doesNotMatch(out, /PW_Old_Set|<profile>/);
        assert.equal(
            out.replace(/\n {4}<networkMemberGroups>[\s\S]*?<\/networkMemberGroups>/, ''),
            NETWORK.replace(/\n {4}<networkMemberGroups>[\s\S]*?<\/networkMemberGroups>/, '')
        );
    });

    it('puts the block in alphabetical element order when the Network has none', () => {
        const bare = NETWORK.replace(/\n {4}<networkMemberGroups>[\s\S]*?<\/networkMemberGroups>/, '');
        const out = withMemberGroups(bare, ['PW_Portal_Member']);
        assert.ok(out.indexOf('<headlessRegistrationTemplate>') < out.indexOf('<networkMemberGroups>'));
        assert.ok(out.indexOf('<networkMemberGroups>') < out.indexOf('<networkPageOverrides>'));
    });

    it('is stable: a second run changes nothing', () => {
        const once = withMemberGroups(NETWORK, ['PW_Portal_Member']);
        assert.equal(withMemberGroups(once, ['PW_Portal_Member']), once);
    });
});

describe('the score', () => {
    const model = loadModel(ROOT);

    it('names exactly one plain set as the Network member, assigned directly and in no group', () => {
        assert.deepEqual(networkMemberSets(model), ['PW_Portal_Member']);
        const member = model.permissionSets.find((set) => set.networkMember);
        const portal = model.permissionSets.find((set) => set.apiName === 'PW_Volunteer_Portal');
        assert.equal(member?.group, false);
        assert.equal(member?.noDataAccess, true);
        assert.ok(portal?.group);
        assert.ok(model.permissionSets.every((set) => !set.includes.includes(member?.alias ?? '')));
    });

    it('refuses a group as the Network member', () => {
        const broken = {
            ...model,
            permissionSets: model.permissionSets.map((set) =>
                set.apiName === 'PW_Volunteer_Portal' ? { ...set, networkMember: true } : set
            )
        };
        assert.ok(validate(broken).some((problem) => problem.includes('a Network cannot name a group')));
    });

    it('refuses the Network member set inside a group, where it would not make a member', () => {
        const broken = {
            ...model,
            permissionSets: model.permissionSets.map((set) =>
                set.apiName === 'PW_Volunteer_Portal' ? { ...set, includes: [...set.includes, 'portalMember'] } : set
            )
        };
        assert.ok(validate(broken).some((problem) => problem.includes('does not make a site member')));
    });
});

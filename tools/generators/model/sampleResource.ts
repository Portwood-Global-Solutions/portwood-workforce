// The sample-data plan as the static resource PW_SampleDataPlan (card SET-007), so an org can load
// sample data in Apex with no outside connection. It holds the same plan as
// score/model/generated/sample-data-plan.json, plus the word lists its rules draw from
// (tools/sample-data/words.ts), as one line of JSON.
import {
    AREA_CODES,
    CODE_ALPHABET,
    COMPANIES,
    FIRST_NAMES,
    IP_PREFIXES,
    LAST_NAMES,
    SENTENCES,
    STATES,
    STREETS,
    TIME_ZONES,
    TOWNS,
    USER_AGENTS
} from '../../sample-data/words.ts';
import { METADATA_ROOT, generatedHeader } from './metadata.ts';

export const SAMPLE_RESOURCE_NAME = 'PW_SampleDataPlan';
export const SAMPLE_RESOURCE_FILE = `${METADATA_ROOT}/staticresources/${SAMPLE_RESOURCE_NAME}.json`;
export const SAMPLE_RESOURCE_META = `${METADATA_ROOT}/staticresources/${SAMPLE_RESOURCE_NAME}.resource-meta.xml`;

/** The word lists, by the names the Apex rules read them by. */
export const SAMPLE_WORDS: Readonly<Record<string, readonly string[]>> = {
    firstNames: FIRST_NAMES,
    lastNames: LAST_NAMES,
    towns: TOWNS,
    streets: STREETS,
    states: STATES,
    companies: COMPANIES,
    sentences: SENTENCES,
    timeZones: TIME_ZONES,
    userAgents: USER_AGENTS,
    areaCodes: AREA_CODES,
    ipPrefixes: IP_PREFIXES,
    codeAlphabet: [CODE_ALPHABET]
};

/** The parts of the plan the resource keeps: everything but the notes for people. */
export interface ResourcePlan {
    readonly version: number;
    readonly objects: readonly unknown[];
}

/**
 * The static resource and its meta file for a plan.
 * @param plan the plan sample-data-plan.json holds
 */
export function sampleResourceFiles(plan: ResourcePlan): Map<string, string> {
    const header = generatedHeader('score/model/*.yaml and tools/sample-data/words.ts');
    const body = { _generated: header, version: plan.version, objects: plan.objects, words: SAMPLE_WORDS };
    const meta = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        `<!-- ${header} -->`,
        '<StaticResource xmlns="http://soap.sforce.com/2006/04/metadata">',
        '    <cacheControl>Private</cacheControl>',
        '    <contentType>application/json</contentType>',
        '    <description>Portwood sample data plan: objects, counts, field rules, and word lists for the Apex loader</description>',
        '</StaticResource>',
        ''
    ].join('\n');
    return new Map([
        [SAMPLE_RESOURCE_FILE, `${JSON.stringify(body)}\n`],
        [SAMPLE_RESOURCE_META, meta]
    ]);
}

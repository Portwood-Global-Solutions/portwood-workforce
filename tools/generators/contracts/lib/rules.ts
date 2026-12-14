// The rules every contract must meet. The generator refuses to run while any fails, and the
// validator lists them all. Most rules keep the generated Apex compiling and Code Analyzer at zero.

import {
    ACCESS,
    AURA_CALLERS,
    CALLERS,
    EXPOSURES,
    TOKEN_CALLERS,
    type Contract,
    type ContractSet,
    type Field,
    type Operation,
    type Problem,
    type TypeRef,
    namedTypes
} from './model.ts';
import {
    CONSOLE_SEGMENT,
    consolePath,
    consoleResourceName,
    consoleTestName,
    dtoName,
    guestResourceName,
    guestOps,
    guestTestName,
    partInterfaceName,
    partStubName,
    partAccessor,
    restSegment,
    servicesName,
    staffOps
} from './apex.ts';
import { RESERVED_TS_NAMES } from './typescript.ts';

/** Apex reserved words (case-insensitive); none may name a field, input, or operation. */
export const APEX_RESERVED = new Set(
    (
        'abstract activate and any array as asc autonomous begin bigdecimal blob boolean break bulk by byte ' +
        'case cast catch char class collect commit const continue currency date datetime decimal default ' +
        'delete desc do double else end enum exception exit export extends false final finally float for ' +
        'from global goto group having hint if implements import in inner insert instanceof int integer ' +
        'interface into join last_90_days last_month last_n_days last_week like limit list long loop map ' +
        'merge new next_90_days next_month next_n_days next_week not null nulls number object of on or ' +
        'outer override package parallel pragma private protected public retrieve return returning ' +
        'rollback savepoint search select set short sort stat static string super switch synchronized ' +
        'system testmethod then this this_month this_week throw time today tolabel tomorrow transaction ' +
        'trigger true try type undelete update upsert using virtual void webservice when where while ' +
        'yesterday'
    ).split(' ')
);

/** Words Code Analyzer's sensitive-data rule looks for in names. */
const SENSITIVE_WORDS = ['token', 'signature', 'hash', 'pin', 'secret', 'password', 'passcode'];

const MAX_FIELDS = 15;
const MAX_CONTROLLER_METHODS = 19;
const MAX_APEX_NAME = 40;
const MAX_LABEL_NAME = 80;
const MAX_STAFF_INPUTS = 3;
const MAX_PORTAL_INPUTS = 2;
const LOWER_CAMEL = /^[a-z][a-zA-Z0-9]*$/;
const PASCAL = /^[A-Z][a-zA-Z0-9]*$/;
const ERROR_KEY = /^PW_Error_[A-Z][A-Za-z0-9]*(_[A-Z0-9][A-Za-z0-9]*)*$/;
const OBJECT_API = /^(PW_[A-Za-z0-9_]+__(c|mdt|e)|[A-Z][A-Za-z]+)$/;

function words(name: string): string[] {
    return name
        .replace(/([a-z0-9])([A-Z])/g, '$1 $2')
        .toLowerCase()
        .split(/[\s_]+/);
}

function checkName(name: string, what: string, add: (message: string) => void): void {
    if (!LOWER_CAMEL.test(name)) {
        add(`${what} ${name} should be lower camel case`);
    }
    if (APEX_RESERVED.has(name.toLowerCase())) {
        add(`${what} ${name} is an Apex reserved word`);
    }
    const sensitive = words(name).find((word) => SENSITIVE_WORDS.includes(word));
    if (sensitive) {
        add(`${what} ${name} contains "${sensitive}", which Code Analyzer flags as sensitive data`);
    }
}

function moduleWord(module: string): string {
    return module.charAt(0) + module.slice(1).toLowerCase();
}

function refersTo(ref: TypeRef, name: string): boolean {
    return namedTypes(ref).includes(name);
}

function checkField(field: Field, where: string, add: (message: string) => void): void {
    checkName(field.name, `${where} field`, add);
    if (field.type.kind === 'unknown') {
        add(`${where}.${field.name} has an unknown type ${field.raw}`);
    }
    if (field.maxLength !== undefined && !(field.type.kind === 'primitive' && field.type.name === 'String')) {
        add(`${where}.${field.name}: maxLength applies to String only`);
    }
    if (field.maxItems !== undefined && field.type.kind !== 'list') {
        add(`${where}.${field.name}: maxItems applies to lists only`);
    }
    const numeric =
        field.type.kind === 'primitive' && ['Integer', 'Long', 'Decimal', 'Double'].includes(field.type.name);
    if ((field.min !== undefined || field.max !== undefined) && !numeric) {
        add(`${where}.${field.name}: min and max apply to numbers only`);
    }
    if (field.min !== undefined && field.max !== undefined && field.min > field.max) {
        add(`${where}.${field.name}: min is more than max`);
    }
}

function checkOperation(op: Operation, contract: Contract, set: ContractSet, add: (message: string) => void): void {
    const where = `${op.name}`;
    checkName(op.name, 'operation', add);
    if (!op.summary) {
        add(`${where}: summary is required`);
    }
    for (const caller of op.callers) {
        if (!(CALLERS as readonly string[]).includes(caller)) {
            add(`${where}: unknown caller ${caller}`);
        }
    }
    for (const exposure of op.exposure) {
        if (!(EXPOSURES as readonly string[]).includes(exposure)) {
            add(`${where}: unknown exposure ${exposure}`);
        }
    }
    if (op.callers.length === 0 || op.exposure.length === 0) {
        add(`${where}: callers and exposure are required`);
    }
    const tokens = op.callers.filter((caller) => TOKEN_CALLERS.includes(caller));
    if (tokens.length > 0 && tokens.length !== op.callers.length) {
        add(`${where}: guest, lead, and kiosk callers cannot share an operation with staff, public, or system`);
    }
    if (op.callers.includes('public') && op.callers.some((caller) => caller !== 'public' && caller !== 'system')) {
        add(`${where}: public may be mixed only with system`);
    }
    if (tokens.length > 0 && !op.exposure.includes('rest')) {
        add(`${where}: guest, lead, and kiosk callers need rest exposure (the portal reaches Apex only through REST)`);
    }
    if (tokens.length > 0 && op.rest) {
        add(`${where}: guest, lead, and kiosk operations go on the generated PW_Guest*Resource; drop rest: ${op.rest}`);
    }
    if (op.callers.includes('public') && !op.exposure.includes('rest')) {
        add(`${where}: a public caller needs rest exposure`);
    }
    if (op.exposure.includes('rest') && !op.rest && tokens.length === 0 && !op.callers.includes('public')) {
        add(
            `${where}: rest exposure without a guest, lead, kiosk, or public caller needs a hand-built class (rest: PW_<Name>Resource)`
        );
    }
    if (
        op.exposure.includes('aura') &&
        !op.callers.some((caller) => caller === 'staff' || AURA_CALLERS.includes(caller))
    ) {
        add(`${where}: aura exposure needs the staff, lwc, or flow caller`);
    }
    if (op.callers.includes('staff') && !op.exposure.includes('aura')) {
        add(`${where}: a staff caller needs aura exposure`);
    }
    if (op.callers.some((caller) => AURA_CALLERS.includes(caller)) && !op.exposure.includes('aura')) {
        add(`${where}: the lwc and flow callers need aura exposure (they call an @AuraEnabled method)`);
    }
    if (op.callers.includes('staff') && !staffOps(contract).includes(op)) {
        add(
            `${where}: a staff operation needs a Console route (${consolePath(contract, op)}); give it aura exposure and no hand-built rest class`
        );
    }
    if (op.exposure.includes('invocable') !== Boolean(op.invocable)) {
        add(`${where}: invocable exposure and an invocable class name go together`);
    }
    if (op.invocable && !/^PW_[A-Za-z0-9]+Action$/.test(op.invocable)) {
        add(`${where}: invocable class ${op.invocable} should be PW_<Name>Action`);
    }
    if (op.flowUsers && (!op.invocable || op.flowUsers.some((access) => !contract.access.includes(access)))) {
        add(`${where}: flowUsers needs an invocable class, and each must be one of the contract's access names`);
    }
    if (op.rest && !op.exposure.includes('rest')) {
        add(`${where}: a rest class needs rest exposure`);
    }
    if (op.rest && !/^PW_[A-Za-z0-9]+Resource$/.test(op.rest)) {
        add(`${where}: rest class ${op.rest} should be PW_<Name>Resource`);
    }
    if (op.rest && op.callers.includes('public') && !/^PW_Guest[A-Za-z0-9]+Resource$/.test(op.rest)) {
        add(`${where}: a rest class the public reaches should be PW_Guest<Name>Resource`);
    }
    if (op.cacheable && (op.writes.length > 0 || op.publishes.length > 0 || op.audience !== 'staff')) {
        add(`${where}: cacheable is only for read-only staff operations`);
    }
    const limit = op.audience === 'portal' ? MAX_PORTAL_INPUTS : MAX_STAFF_INPUTS;
    if (op.inputs.length > limit) {
        add(`${where}: ${op.inputs.length} inputs; at most ${limit} here (use a request type)`);
    }
    for (const field of op.inputs) {
        checkField(field, `${where} input`, add);
        if (field.type.kind === 'primitive' && field.type.name === 'Boolean') {
            add(`${where}: input ${field.name} is a Boolean; use an enum or a request type`);
        }
        if (['sessionKey', 'identity', 'session'].includes(field.name)) {
            add(`${where}: input name ${field.name} is taken by the generated portal entry point`);
        }
    }
    if (!op.outputRaw) {
        add(`${where}: output is required`);
    }
    const budget = op.budget;
    if (!(
        budget.soql >= 0 &&
        budget.soql <= 100 &&
        budget.dml >= 0 &&
        budget.dml <= 150 &&
        budget.cpuMs > 0 &&
        budget.cpuMs <= 10000
    )) {
        add(`${where}: budget needs soql 0-100, dml 0-150, and cpuMs 1-10000`);
    }
    for (const key of op.errors) {
        if (!set.errors.has(key)) {
            add(`${where}: unknown error ${key}`);
        }
    }
    if (op.audience === 'portal' && !op.errors.includes('PW_Error_Not_Authorized')) {
        add(`${where}: portal operations must list PW_Error_Not_Authorized`);
    }
    for (const alias of [...op.reads, ...op.writes, ...op.publishes]) {
        if (!contract.objects[alias]) {
            add(`${where}: ${alias} is not in the objects map`);
        }
    }
    for (const alias of op.publishes) {
        const api = contract.objects[alias];
        if (api && !api.endsWith('__e')) {
            add(`${where}: publishes ${alias}, which is not a platform event`);
        }
    }
}

/** Checks every contract and returns the problems found, on top of any from loading. */
export function checkContracts(set: ContractSet): Problem[] {
    const problems: Problem[] = [...set.problems];
    const seen = {
        service: new Map<string, string>(),
        module: new Map<string, string>(),
        folder: new Map<string, string>()
    };
    const usedErrors = new Set<string>();
    for (const contract of set.contracts) {
        const add = (message: string): void => {
            problems.push({ file: contract.file, message });
        };
        if (!PASCAL.test(contract.service)) {
            add(`service ${contract.service} should be PascalCase`);
        }
        if (!/^[A-Z]{2,4}$/.test(contract.module)) {
            add(`module ${contract.module} should be 2 to 4 capital letters`);
        }
        if (!/^[a-z][a-z0-9]*$/.test(contract.folder)) {
            add(`folder ${contract.folder} should be lower case letters`);
        }
        for (const [key, map] of Object.entries(seen)) {
            const value = String(contract[key as keyof typeof seen]);
            const prior = map.get(value);
            if (prior) {
                add(`${key} ${value} is also used by ${prior}`);
            }
            map.set(value, contract.file);
        }
        if (!contract.summary) {
            add('summary is required');
        }
        for (const access of contract.access) {
            if (!(ACCESS as readonly string[]).includes(access)) {
                add(`unknown access ${access}; use ${ACCESS.join(', ')}`);
            }
        }
        for (const [alias, api] of Object.entries(contract.objects)) {
            if (!PASCAL.test(alias)) {
                add(`object alias ${alias} should be PascalCase`);
            }
            if (!OBJECT_API.test(api)) {
                add(`object ${alias} has an odd API name ${api}`);
            }
        }
        for (const def of contract.enums) {
            if (def.values.length === 0 || new Set(def.values).size !== def.values.length) {
                add(`enum ${def.name} needs distinct values`);
            }
        }
        for (const op of contract.operations) {
            checkOperation(op, contract, set, add);
            op.errors.forEach((key) => usedErrors.add(key));
        }
        const word = moduleWord(contract.module);
        for (const key of Object.keys(contract.errors)) {
            if (!key.startsWith(`PW_Error_${word}_`)) {
                add(`error ${key} should start with PW_Error_${word}_`);
            }
        }
        const opNames = new Set(contract.operations.map((op) => op.name));
        for (const job of contract.jobs) {
            if (!/^PW_[A-Za-z0-9]+Job$/.test(job.name)) {
                add(`job ${job.name} should be PW_<Name>Job`);
            }
            const target = contract.operations.find((op) => op.name === job.calls);
            if (!opNames.has(job.calls) || !target?.callers.includes('system')) {
                add(`job ${job.name} must call an operation of this service that the system may call`);
            }
        }
        for (const guard of contract.guards) {
            if (!/^PW_[A-Za-z0-9]+Guard$/.test(guard.name)) {
                add(`guard ${guard.name} should be PW_<Object>Guard`);
            }
            if (!contract.objects[guard.object]) {
                add(`guard ${guard.name}: object ${guard.object} is not listed under objects`);
            }
            if (!(guard.error in contract.errors) || guard.summary === '') {
                add(`guard ${guard.name}: needs a summary and an error of this contract`);
            }
            usedErrors.add(guard.error);
        }
        if (staffOps(contract).length > MAX_CONTROLLER_METHODS) {
            add(`more than ${MAX_CONTROLLER_METHODS} staff operations; split the service`);
        }
        if (guestOps(contract).length > MAX_CONTROLLER_METHODS) {
            add(`more than ${MAX_CONTROLLER_METHODS} portal operations; split the service`);
        }
        const partNames = new Set(contract.parts.map((part) => part.name));
        for (const part of contract.parts) {
            if (!PASCAL.test(part.name)) {
                add(`part ${part.name} should be PascalCase`);
            }
            if (!part.summary) {
                add(`part ${part.name} needs a one-line summary`);
            }
            if (APEX_RESERVED.has(partAccessor(part.name).toLowerCase())) {
                add(`part ${part.name} makes the accessor ${partAccessor(part.name)}(), an Apex reserved word`);
            }
            if (!contract.operations.some((op) => op.part === part.name)) {
                add(`part ${part.name} has no operations`);
            }
        }
        for (const op of contract.operations) {
            if (!partNames.has(op.part)) {
                add(`${op.name}: part ${op.part} is not listed under parts`);
            }
        }
        if (restSegment(contract) === CONSOLE_SEGMENT) {
            add(
                `the file name ${CONSOLE_SEGMENT} is taken by the Console routes (/portwood/v1/${CONSOLE_SEGMENT}/*); rename the file`
            );
        }
        const apexNames = [
            guestResourceName(contract),
            guestTestName(contract),
            consoleResourceName(contract),
            consoleTestName(contract),
            servicesName(contract),
            ...contract.parts.flatMap((part) => [
                partInterfaceName(contract, part.name),
                partStubName(contract, part.name)
            ])
        ];
        for (const name of apexNames) {
            if (name.length > MAX_APEX_NAME) {
                add(`${name} is longer than ${MAX_APEX_NAME} characters; shorten the service name`);
            }
        }
    }
    for (const def of set.types.values()) {
        const add = (message: string): void => {
            problems.push({ file: def.source, message });
        };
        if (!PASCAL.test(def.name)) {
            add(`type ${def.name} should be PascalCase`);
        }
        if (dtoName(def.name).length > MAX_APEX_NAME) {
            add(`type ${def.name} makes an Apex class name longer than ${MAX_APEX_NAME} characters`);
        }
        if (RESERVED_TS_NAMES.includes(def.name) || def.name.endsWith('Client')) {
            add(`type ${def.name} clashes with a name the generated client uses`);
        }
        if (!def.description) {
            add(`type ${def.name} needs a description`);
        }
        if (def.fields.length === 0 || def.fields.length > MAX_FIELDS) {
            add(`type ${def.name} has ${def.fields.length} fields; it needs 1 to ${MAX_FIELDS}`);
        }
        for (const field of def.fields) {
            checkField(field, def.name, add);
            if (refersTo(field.type, def.name)) {
                add(`type ${def.name} refers to itself through ${field.name}`);
            }
        }
    }
    for (const def of set.enums.values()) {
        if (RESERVED_TS_NAMES.includes(def.name)) {
            problems.push({
                file: def.source,
                message: `enum ${def.name} clashes with a name the generated client uses`
            });
        }
    }
    for (const [key, error] of set.errors) {
        if (!ERROR_KEY.test(key) || key.length > MAX_LABEL_NAME) {
            problems.push({
                file: error.source,
                message: `error key ${key} should be PW_Error_<Words_Joined>, at most ${MAX_LABEL_NAME} characters`
            });
        }
        if (!error.text || error.text.length > 1000) {
            problems.push({
                file: error.source,
                message: `error ${key} needs plain-language text under 1000 characters`
            });
        }
        if (
            !usedErrors.has(key) &&
            !['PW_Error_Not_Implemented', 'PW_Error_Unexpected', 'PW_Error_Stale_Record'].includes(key)
        ) {
            problems.push({ file: error.source, message: `error ${key} is not raised by any operation` });
        }
    }
    return problems;
}

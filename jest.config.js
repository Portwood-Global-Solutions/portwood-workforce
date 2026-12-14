// Jest for Lightning web components (card PLT-004): sfdx-lwc-jest finds every test under
// force-app/**/lwc/**/__tests__, and tools/lwc-harness/setup.ts runs the axe rules after each test.
// The React bundles keep their own Vitest runs.
import sfdxLwcJest from '@salesforce/sfdx-lwc-jest/config.js';

const { jestConfig } = sfdxLwcJest;

export default {
    ...jestConfig,
    testMatch: ['<rootDir>/force-app/**/lwc/**/__tests__/**/*.test.[jt]s'],
    testPathIgnorePatterns: ['/node_modules/', '<rootDir>/.worktrees/'],
    modulePathIgnorePatterns: ['<rootDir>/.worktrees/', '<rootDir>/.localdevserver/'],
    setupFilesAfterEnv: [...jestConfig.setupFilesAfterEnv, '<rootDir>/tools/lwc-harness/setup.ts']
};

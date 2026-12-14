// Runs after the test framework in every Lightning web component test (jest.config.js).
// The axe rules for WCAG 2.1 A and AA run on what each test leaves rendered, and any problem fails
// that test. `expect(element).toBeAccessible()` checks a moment inside a test the same way.
// sa11y's `full` ruleset holds every axe WCAG 2.1 A and AA rule; test:lwc selects it
// (SA11Y_RULESET=full), since sa11y reads the ruleset before this file runs.
import { registerSa11yMatcher, setup } from '@sa11y/jest';

registerSa11yMatcher();
setup({
    autoCheckOpts: {
        runAfterEach: true,
        cleanupAfterEach: true,
        consolidateResults: true
    },
    renderedDOMSaveOpts: {}
});

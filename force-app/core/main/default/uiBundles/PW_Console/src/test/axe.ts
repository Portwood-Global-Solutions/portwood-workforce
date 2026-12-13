import axe from 'axe-core';
import { expect } from 'vitest';

/**
 * Runs axe-core on rendered markup. jsdom has no layout, so color contrast is
 * checked on the tokens instead (tools/generators/tokens/contrast.ts), and a
 * component shown on its own is not inside the page's landmarks.
 */
export async function expectNoAxeViolations(
  container: Element = document.body
): Promise<void> {
  const results = await axe.run(container, {
    rules: {
      'color-contrast': { enabled: false },
      region: { enabled: false },
    },
  });
  const found = results.violations.map(
    violation =>
      `${violation.id}: ${violation.nodes.map(node => node.target.join(' ')).join(', ')}`
  );
  expect(found).toEqual([]);
}

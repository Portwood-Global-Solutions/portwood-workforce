import axe from 'axe-core';
import { expect } from 'vitest';

/**
 * Fails the test when axe-core finds a WCAG 2.1 AA problem in the page.
 * jsdom has no layout, so contrast is checked on the tokens instead
 * (tools/generators/tokens/contrast.ts), and a page under test may sit
 * outside the portal's landmarks.
 */
export async function expectNoAxeViolations(
  root: Element = document.body
): Promise<void> {
  const { violations } = await axe.run(root, {
    runOnly: {
      type: 'tag',
      values: ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa'],
    },
    rules: { 'color-contrast': { enabled: false }, region: { enabled: false } },
  });
  expect(
    violations.map(
      v => `${v.id}: ${v.nodes.map(n => n.target.join(' ')).join(', ')}`
    )
  ).toEqual([]);
}

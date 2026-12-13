import { screen, within } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import { Steps } from './Steps';

describe('Steps', () => {
  it('says where you are in words, not only color', async () => {
    renderWithProviders(
      <Steps
        steps={[
          { id: 'a', label: 'Program' },
          { id: 'b', label: 'When' },
          { id: 'c', label: 'Check' },
        ]}
        currentIndex={1}
      />
    );
    const nav = screen.getByRole('navigation', { name: 'Your progress' });
    expect(within(nav).getByText('Step 2 of 3')).toBeInTheDocument();
    const items = within(nav).getAllByRole('listitem');
    expect(items[0]).toHaveTextContent('Program, done');
    expect(items[1]).toHaveTextContent('When, you are here');
    expect(items[2]).toHaveTextContent('Check, not yet');
    expect(items[1]).toHaveAttribute('aria-current', 'step');
    await expectNoAxeViolations();
  });
});

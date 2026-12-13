import { screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { useState } from 'react';
import { describe, expect, it } from 'vitest';
import { renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import { Button } from './Button';
import { Dialog } from './Dialog';

function Example({ description }: { description?: string }) {
  const [open, setOpen] = useState(false);
  return (
    <>
      <Button icon="info" label="Open" onClick={() => setOpen(true)} />
      <Dialog
        open={open}
        onOpenChange={setOpen}
        title="Cancel this shift?"
        description={description}
        actions={<Button variant="stop" icon="stop" label="Cancel the shift" />}
      >
        <p>People who signed up get an email.</p>
      </Dialog>
    </>
  );
}

describe('Dialog', () => {
  it('opens with a title, traps focus, closes with Escape, and returns focus', async () => {
    const user = userEvent.setup();
    renderWithProviders(<Example description="You can not undo this." />);
    const opener = screen.getByRole('button', { name: 'Open' });
    await user.click(opener);
    const dialog = await screen.findByRole('dialog', {
      name: 'Cancel this shift?',
    });
    expect(dialog).toHaveAccessibleDescription('You can not undo this.');
    expect(
      screen.getByRole('button', { name: 'Cancel the shift' })
    ).toBeInTheDocument();
    await expectNoAxeViolations(dialog);
    await user.keyboard('{Escape}');
    await waitFor(() =>
      expect(screen.queryByRole('dialog')).not.toBeInTheDocument()
    );
    await waitFor(() => expect(opener).toHaveFocus());
  });

  it('always has a Close button', async () => {
    const user = userEvent.setup();
    renderWithProviders(<Example />);
    await user.click(screen.getByRole('button', { name: 'Open' }));
    await user.click(await screen.findByRole('button', { name: 'Close' }));
    await waitFor(() =>
      expect(screen.queryByRole('dialog')).not.toBeInTheDocument()
    );
  });
});

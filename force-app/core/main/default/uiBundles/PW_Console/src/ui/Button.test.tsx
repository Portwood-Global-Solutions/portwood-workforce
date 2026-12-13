import { screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it, vi } from 'vitest';
import { renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import { Button, ButtonLink, LinkButton } from './Button';
import { ICONS, Icon } from './Icon';

describe('Button', () => {
  it('shows words and an icon, and marks blue and red buttons', async () => {
    renderWithProviders(
      <>
        <Button variant="go" icon="next" iconPosition="end" label="Next" />
        <Button variant="stop" icon="stop" label="Stop" />
        <Button icon="help" label="Help" />
      </>
    );
    const go = screen.getByRole('button', { name: 'Next' });
    expect(go).toHaveAttribute('data-pw-action', 'go');
    expect(go).toHaveAttribute('type', 'button');
    expect(go.querySelector('svg')).not.toBeNull();
    expect(go.lastElementChild?.tagName.toLowerCase()).toBe('svg');
    expect(screen.getByRole('button', { name: 'Stop' })).toHaveClass(
      'pw-button--stop'
    );
    expect(screen.getByRole('button', { name: 'Help' })).toHaveAttribute(
      'data-pw-action',
      'plain'
    );
    await expectNoAxeViolations();
  });

  it('stays focusable but ignores clicks while busy', async () => {
    const user = userEvent.setup();
    const onClick = vi.fn();
    const { rerender } = renderWithProviders(
      <Button
        variant="go"
        icon="publish"
        label="Publish"
        busy
        busyLabel="Saving…"
        onClick={onClick}
      />
    );
    const busy = screen.getByRole('button', { name: 'Saving…' });
    expect(busy).toHaveAttribute('aria-busy', 'true');
    expect(busy).toHaveAttribute('aria-disabled', 'true');
    await user.click(busy);
    expect(onClick).not.toHaveBeenCalled();
    rerender(
      <Button variant="go" icon="publish" label="Publish" onClick={onClick} />
    );
    await user.click(screen.getByRole('button', { name: 'Publish' }));
    expect(onClick).toHaveBeenCalledTimes(1);
  });

  it('keeps the label while busy when there is no busy label', () => {
    renderWithProviders(<Button icon="retry" label="Try again" busy />);
    expect(screen.getByRole('button', { name: 'Try again' })).toHaveAttribute(
      'aria-busy',
      'true'
    );
  });
});

describe('LinkButton and ButtonLink', () => {
  it('looks like a link but acts as a button', async () => {
    const user = userEvent.setup();
    const onClick = vi.fn();
    renderWithProviders(
      <LinkButton icon="back" label="Back" action="back" onClick={onClick} />
    );
    const back = screen.getByRole('button', { name: 'Back' });
    expect(back).toHaveAttribute('data-pw-action', 'back');
    await user.click(back);
    expect(onClick).toHaveBeenCalled();
  });

  it('uses "link" as the default action', () => {
    renderWithProviders(<LinkButton icon="link" label="More" />);
    expect(screen.getByRole('button', { name: 'More' })).toHaveAttribute(
      'data-pw-action',
      'link'
    );
  });

  it('goes to a route and looks like a button', () => {
    renderWithProviders(
      <ButtonLink to="/demo" variant="go" icon="add" label="Start" />
    );
    const link = screen.getByRole('link', { name: 'Start' });
    expect(link).toHaveAttribute('href', '/demo');
    expect(link).toHaveClass('pw-button', 'pw-button--go');
  });
});

describe('Icon', () => {
  it('draws every named icon and hides it from screen readers', () => {
    const { container } = renderWithProviders(
      <>
        {Object.keys(ICONS).map(name => (
          <Icon
            key={name}
            name={name as keyof typeof ICONS}
            size="sm"
            className="extra"
          />
        ))}
      </>
    );
    const svgs = container.querySelectorAll('svg');
    expect(svgs).toHaveLength(Object.keys(ICONS).length);
    svgs.forEach(svg => expect(svg).toHaveAttribute('aria-hidden', 'true'));
    expect(container.querySelector('.pw-icon--spin')).not.toBeNull();
  });
});

import { screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import { Card } from './Card';
import { Heading } from './Heading';
import { Notice } from './Notice';
import { StatTile } from './StatTile';
import { StatusBadge } from './StatusBadge';
import { VisuallyHidden } from './VisuallyHidden';
import { cx } from './cx';

describe('Card', () => {
  it('is a titled region with a body and actions', async () => {
    renderWithProviders(
      <Card
        title="Today"
        icon="calendar"
        level={3}
        actions={<button type="button">Do it</button>}
      >
        <p>Three shifts</p>
      </Card>
    );
    const region = screen.getByRole('region', { name: 'Today' });
    expect(
      screen.getByRole('heading', { level: 3, name: 'Today' })
    ).toBeInTheDocument();
    expect(region).toHaveTextContent('Three shifts');
    expect(screen.getByRole('button', { name: 'Do it' })).toBeInTheDocument();
    await expectNoAxeViolations();
  });

  it('can be a plain box', () => {
    const { container } = renderWithProviders(<Card />);
    expect(container.querySelector('.pw-card')).not.toBeNull();
    expect(container.querySelector('.pw-card__body')).toBeNull();
  });
});

describe('StatTile and StatusBadge', () => {
  it('shows a number with words, never color alone', async () => {
    renderWithProviders(
      <StatTile
        label="Hours this month"
        value="1,240"
        icon="clock"
        detail="2 more than last week"
        status="warning"
      />
    );
    const tile = screen.getByRole('group', { name: 'Hours this month' });
    expect(tile).toHaveTextContent('1,240');
    expect(tile).toHaveTextContent('Due soon');
    expect(tile).toHaveTextContent('2 more than last week');
    await expectNoAxeViolations();
  });

  it('uses the plain status word unless given one', () => {
    renderWithProviders(
      <>
        <StatusBadge tone="success" />
        <StatusBadge tone="danger" label="Expired" />
      </>
    );
    expect(screen.getByText('All set')).toBeInTheDocument();
    expect(screen.getByText('Expired').closest('.pw-badge')).toHaveAttribute(
      'data-tone',
      'danger'
    );
  });
});

describe('Notice, Heading, VisuallyHidden, cx', () => {
  it('renders the pieces', () => {
    renderWithProviders(
      <>
        <Notice tone="info" title="Heads up" role="status">
          <p>Details</p>
        </Notice>
        <Heading level={4}>Small title</Heading>
        <VisuallyHidden>Only for screen readers</VisuallyHidden>
      </>
    );
    expect(screen.getByRole('status')).toHaveTextContent('Heads upDetails');
    expect(screen.getByRole('heading', { level: 4 })).toHaveTextContent(
      'Small title'
    );
    expect(screen.getByText('Only for screen readers')).toHaveClass(
      'pw-visually-hidden'
    );
    expect(cx('a', false, undefined, 'b', null)).toBe('a b');
  });
});

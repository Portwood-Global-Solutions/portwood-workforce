import { screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it, vi } from 'vitest';
import { renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import { Table, type TableColumn } from './Table';

type Row = { id: string; name: string; hours: number };
const columns: TableColumn<Row>[] = [
  { id: 'name', header: 'Name', cell: row => row.name, rowHeader: true },
  { id: 'hours', header: 'Hours', cell: row => row.hours, align: 'end' },
];
const rows: Row[] = [
  { id: '1', name: 'Ana', hours: 12 },
  { id: '2', name: 'Bo', hours: 3 },
];

describe('Table', () => {
  it('has a caption, column headers, and row headers', async () => {
    renderWithProviders(
      <Table
        caption="Hours by person"
        columns={columns}
        rows={rows}
        rowKey={r => r.id}
      />
    );
    const table = screen.getByRole('table', { name: 'Hours by person' });
    expect(table).toBeInTheDocument();
    expect(screen.getAllByRole('columnheader').map(h => h.textContent)).toEqual(
      ['Name', 'Hours']
    );
    expect(screen.getByRole('rowheader', { name: 'Ana' })).toBeInTheDocument();
    expect(screen.getByRole('cell', { name: '12' })).toHaveClass(
      'pw-table__cell--end'
    );
    await expectNoAxeViolations();
  });

  it('says when it is loading', () => {
    renderWithProviders(
      <Table
        caption="List"
        captionHidden
        columns={columns}
        rows={[]}
        rowKey={r => r.id}
        state="loading"
      />
    );
    expect(screen.getByRole('table')).toHaveAttribute('aria-busy', 'true');
    expect(screen.getByRole('status')).toHaveTextContent('Getting the list…');
  });

  it('says when it is empty, with a way to add the first row', () => {
    renderWithProviders(
      <Table
        caption="List"
        columns={columns}
        rows={[]}
        rowKey={r => r.id}
        emptyAction={<button type="button">Add one</button>}
      />
    );
    expect(screen.getByText('Nothing here yet.')).toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'Add one' })).toBeInTheDocument();
  });

  it('uses a custom empty message', () => {
    renderWithProviders(
      <Table
        caption="List"
        columns={columns}
        rows={[]}
        rowKey={r => r.id}
        emptyMessage="No shifts yet."
      />
    );
    expect(screen.getByText('No shifts yet.')).toBeInTheDocument();
  });

  it('says when it failed and offers to try again', async () => {
    const user = userEvent.setup();
    const onRetry = vi.fn();
    renderWithProviders(
      <Table
        caption="List"
        columns={columns}
        rows={[]}
        rowKey={r => r.id}
        state="error"
        onRetry={onRetry}
      />
    );
    expect(screen.getByRole('alert')).toHaveTextContent(
      'We could not get this list.'
    );
    await user.click(screen.getByRole('button', { name: 'Try again' }));
    expect(onRetry).toHaveBeenCalled();
  });

  it('shows a custom error without a retry', () => {
    renderWithProviders(
      <Table
        caption="List"
        columns={columns}
        rows={[]}
        rowKey={r => r.id}
        state="error"
        errorMessage="Offline."
      />
    );
    expect(screen.getByRole('alert')).toHaveTextContent('Offline.');
    expect(screen.queryByRole('button')).not.toBeInTheDocument();
  });
});

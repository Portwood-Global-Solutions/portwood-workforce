import type { ReactNode } from 'react';
import { useI18n } from '@/i18n';
import { Button } from './Button';
import { cx } from './cx';
import { Icon } from './Icon';

export interface TableColumn<Row> {
  id: string;
  header: string;
  cell: (row: Row) => ReactNode;
  align?: 'start' | 'end';
  /** The column that names each row (read first by screen readers). */
  rowHeader?: boolean;
}

export type TableState = 'ready' | 'loading' | 'error';

export interface TableProps<Row> {
  /** Every table has a caption; hide it visually if the page heading says the same. */
  caption: string;
  captionHidden?: boolean;
  columns: TableColumn<Row>[];
  rows: Row[];
  rowKey: (row: Row) => string;
  state?: TableState;
  emptyMessage?: string;
  /** For example a blue button that starts the wizard to add the first row. */
  emptyAction?: ReactNode;
  errorMessage?: string;
  onRetry?: () => void;
  className?: string;
}

export function Table<Row>({
  caption,
  captionHidden,
  columns,
  rows,
  rowKey,
  state = 'ready',
  emptyMessage,
  emptyAction,
  errorMessage,
  onRetry,
  className,
}: TableProps<Row>) {
  const { t } = useI18n();
  const span = columns.length;

  let body: ReactNode;
  if (state === 'loading') {
    body = (
      <tr>
        <td colSpan={span} className="pw-table__message">
          <span role="status" className="pw-table__status">
            <Icon name="loading" />
            {t('common.table.loading')}
          </span>
        </td>
      </tr>
    );
  } else if (state === 'error') {
    body = (
      <tr>
        <td colSpan={span} className="pw-table__message">
          <div
            role="alert"
            className="pw-table__status pw-table__status--error"
          >
            <Icon name="danger" />
            {errorMessage ?? t('common.table.error')}
          </div>
          {onRetry && (
            <Button
              icon="retry"
              label={t('common.action.retry')}
              onClick={onRetry}
            />
          )}
        </td>
      </tr>
    );
  } else if (rows.length === 0) {
    body = (
      <tr>
        <td colSpan={span} className="pw-table__message">
          <p className="pw-table__status">
            <Icon name="inbox" />
            {emptyMessage ?? t('common.table.empty')}
          </p>
          {emptyAction}
        </td>
      </tr>
    );
  } else {
    body = rows.map(row => (
      <tr key={rowKey(row)}>
        {columns.map(column =>
          column.rowHeader ? (
            <th
              key={column.id}
              scope="row"
              className={cx(column.align === 'end' && 'pw-table__cell--end')}
              data-label={column.header}
            >
              {column.cell(row)}
            </th>
          ) : (
            <td
              key={column.id}
              className={cx(column.align === 'end' && 'pw-table__cell--end')}
              data-label={column.header}
            >
              {column.cell(row)}
            </td>
          )
        )}
      </tr>
    ));
  }

  return (
    <div className={cx('pw-table-wrap', className)}>
      <table className="pw-table" aria-busy={state === 'loading' || undefined}>
        <caption
          className={cx(
            'pw-table__caption',
            captionHidden && 'pw-visually-hidden'
          )}
        >
          {caption}
        </caption>
        <thead>
          <tr>
            {columns.map(column => (
              <th
                key={column.id}
                scope="col"
                className={cx(column.align === 'end' && 'pw-table__cell--end')}
              >
                {column.header}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>{body}</tbody>
      </table>
    </div>
  );
}

import { useEffect, useState } from 'react';
import type { ConsoleClient, SignedWaiverView } from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import {
  Dialog,
  Icon,
  StatusBadge,
  Table,
  type StatusTone,
  type TableColumn,
  type TableState,
} from '@/ui';

const STATUS: Record<
  SignedWaiverView['status'],
  { tone: StatusTone; key: MessageKey }
> = {
  Valid: { tone: 'success', key: 'signedWaivers.state.signed' },
  Pending: { tone: 'info', key: 'signedWaivers.state.pending' },
  Expired: { tone: 'danger', key: 'signedWaivers.state.expired' },
  Revoked: { tone: 'danger', key: 'signedWaivers.state.revoked' },
};

/** Newest first. */
export function newestFirst(rows: SignedWaiverView[]): SignedWaiverView[] {
  return [...rows].sort((a, b) => b.signedOn.localeCompare(a.signedOn));
}

/** Every waiver one person signed, with the signed copy of each. */
export function SignedCopiesDialog({
  client,
  person,
  onClose,
}: {
  client: ConsoleClient;
  person: { contactId: string; contactName: string } | null;
  onClose: () => void;
}) {
  const { t, formatDateTime, formatDate } = useI18n();
  const [loaded, setLoaded] = useState<{
    contactId: string;
    rows: SignedWaiverView[];
    state: TableState;
  } | null>(null);
  const contactId = person?.contactId;
  const current = loaded?.contactId === contactId ? loaded : null;
  const rows = current?.rows ?? [];
  const state: TableState = current?.state ?? 'loading';

  useEffect(() => {
    if (!contactId) return;
    let active = true;
    client.waiver.listSignedWaivers({ contactIds: [contactId] }).then(
      found => {
        if (active)
          setLoaded({ contactId, rows: newestFirst(found), state: 'ready' });
      },
      () => {
        if (active) setLoaded({ contactId, rows: [], state: 'error' });
      }
    );
    return () => {
      active = false;
    };
  }, [client, contactId]);

  const columns: TableColumn<SignedWaiverView>[] = [
    {
      id: 'waiver',
      header: t('signedWaivers.copies.waiver'),
      cell: s =>
        t('signedWaivers.copies.version', {
          name: s.templateName,
          version: s.version,
        }),
      rowHeader: true,
    },
    {
      id: 'signedOn',
      header: t('signedWaivers.copies.signedOn'),
      cell: s => formatDateTime(s.signedOn),
    },
    {
      id: 'by',
      header: t('signedWaivers.copies.signedBy'),
      cell: s => s.signedByName,
    },
    {
      id: 'status',
      header: t('signedWaivers.list.status'),
      cell: s => (
        <StatusBadge
          tone={STATUS[s.status].tone}
          label={t(STATUS[s.status].key)}
        />
      ),
    },
    {
      id: 'expires',
      header: t('signedWaivers.list.expires'),
      cell: s =>
        s.expiresOn ? formatDate(s.expiresOn) : t('signedWaivers.list.never'),
    },
    {
      id: 'copy',
      header: t('signedWaivers.copies.copy'),
      cell: s =>
        s.signedPdf ? (
          <a
            className="pw-signed-copy"
            href={s.signedPdf.downloadUrl}
            target="_blank"
            rel="noopener noreferrer"
          >
            <Icon name="waiver" size="sm" />
            {t('signedWaivers.copies.open', { name: s.templateName })}
          </a>
        ) : (
          t('signedWaivers.copies.none')
        ),
    },
  ];

  return (
    <Dialog
      open={person !== null}
      onOpenChange={open => !open && onClose()}
      title={t('signedWaivers.copies.title', {
        name: person?.contactName ?? '',
      })}
    >
      <Table
        caption={t('signedWaivers.copies.caption')}
        captionHidden
        columns={columns}
        rows={rows}
        rowKey={s => s.acceptanceId}
        state={state}
        emptyMessage={t('signedWaivers.copies.empty')}
        errorMessage={t('signedWaivers.copies.error')}
      />
    </Dialog>
  );
}

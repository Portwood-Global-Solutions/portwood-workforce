import { useEffect, useMemo, useRef, useState } from 'react';
import { usePortalClient } from '@/api/ApiProvider';
import type { SignWaiverResult } from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  Icon,
  LinkButton,
  Notice,
  Page,
  StatusBadge,
  Table,
  type TableColumn,
  type TableState,
} from '@/ui';
import { SignWaiverForm } from './SignWaiverForm';
import {
  messageKeyFor,
  pageCount,
  pageOf,
  safeDownloadUrl,
  sortSigned,
  sortToSign,
  statusBadge,
  waiverKey,
  waiverTitle,
  WAIVER_PAGE_SIZE,
  type SignedWaiverView,
  type WaiverToSign,
} from './signWaivers';
import './signWaivers.css';

type View = 'toSign' | 'signed';

interface Loaded<Row> {
  state: TableState;
  rows: Row[];
  error?: MessageKey;
}

interface Done {
  waiver: WaiverToSign;
  result: SignWaiverResult;
}

function loading<Row>(): Loaded<Row> {
  return { state: 'loading', rows: [] };
}

/** Previous · Page 2 of 4 · Next, only when there is more than one page. */
function Pager({
  page,
  pages,
  onPage,
}: {
  page: number;
  pages: number;
  onPage: (page: number) => void;
}) {
  const { t } = useI18n();
  if (pages <= 1) return null;
  return (
    <nav
      aria-label={t('signWaivers.page.label')}
      className="pw-sign-waivers__pages"
    >
      <Button
        icon="back"
        label={t('signWaivers.page.previous')}
        disabled={page <= 1}
        onClick={() => onPage(page - 1)}
      />
      <span role="status">{t('signWaivers.page.status', { page, pages })}</span>
      <Button
        icon="next"
        iconPosition="end"
        label={t('signWaivers.page.next')}
        disabled={page >= pages}
        onClick={() => onPage(page + 1)}
      />
    </nav>
  );
}

/**
 * Waivers ({{site}}/#/waivers): the waivers to sign, one waiver to read and
 * sign, and the waivers already signed. A refused session is cleared by the
 * client (ApiProvider), so the route guard shows Sign in.
 */
export function SignWaiversScreen({
  pageSize = WAIVER_PAGE_SIZE,
}: {
  pageSize?: number;
}) {
  const client = usePortalClient();
  const { t, plural, locale, formatDate } = useI18n();
  const [view, setView] = useState<View>('toSign');
  const [toSign, setToSign] = useState<Loaded<WaiverToSign>>(loading);
  const [signed, setSigned] = useState<Loaded<SignedWaiverView>>(loading);
  const [toSignAttempt, setToSignAttempt] = useState(0);
  const [signedAttempt, setSignedAttempt] = useState(0);
  const [toSignPage, setToSignPage] = useState(1);
  const [signedPage, setSignedPage] = useState(1);
  const [open, setOpen] = useState<WaiverToSign | null>(null);
  const [done, setDone] = useState<Done | null>(null);
  const returnFocus = useRef<string | null>(null);

  useEffect(() => {
    let live = true;
    client.waiver.listWaiversToSign({ forContactId: null }).then(
      rows =>
        live && setToSign({ state: 'ready', rows: sortToSign(rows, locale) }),
      error =>
        live &&
        setToSign({
          state: 'error',
          rows: [],
          error: messageKeyFor(error, 'signWaivers.error.load'),
        })
    );
    return () => {
      live = false;
    };
  }, [client, locale, toSignAttempt]);

  useEffect(() => {
    let live = true;
    client.waiver.listMySignedWaivers().then(
      rows => live && setSigned({ state: 'ready', rows: sortSigned(rows) }),
      error =>
        live &&
        setSigned({
          state: 'error',
          rows: [],
          error: messageKeyFor(error, 'signWaivers.error.load'),
        })
    );
    return () => {
      live = false;
    };
  }, [client, signedAttempt]);

  // Back on the list, keyboard users land on the row they opened.
  useEffect(() => {
    if (!open && !done && returnFocus.current) {
      document.getElementById(returnFocus.current)?.focus();
      returnFocus.current = null;
    }
  }, [open, done]);

  const reloadToSign = () => {
    setToSign(loading());
    setToSignAttempt(n => n + 1);
  };
  const reloadSigned = () => {
    setSigned(loading());
    setSignedAttempt(n => n + 1);
  };

  const toSignPages = pageCount(toSign.rows.length, pageSize);
  const signedPages = pageCount(signed.rows.length, pageSize);
  const toSignShown = useMemo(
    () => pageOf(toSign.rows, Math.min(toSignPage, toSignPages), pageSize),
    [toSign.rows, toSignPage, toSignPages, pageSize]
  );
  const signedShown = useMemo(
    () => pageOf(signed.rows, Math.min(signedPage, signedPages), pageSize),
    [signed.rows, signedPage, signedPages, pageSize]
  );

  const header = {
    icon: 'waiver' as const,
    eyebrow: t('signWaivers.eyebrow'),
    title: t('signWaivers.title'),
    intro: t('signWaivers.intro'),
  };

  const backToList = (
    <div>
      <LinkButton
        action="back"
        icon="back"
        label={t('signWaivers.sign.back')}
        onClick={() => {
          setOpen(null);
          setDone(null);
        }}
      />
    </div>
  );

  if (done) {
    const pdf = safeDownloadUrl(done.result.signedPdf?.downloadUrl);
    return (
      <Page {...header} width="measure">
        <div className="pw-sign-waivers">
          {backToList}
          <Notice
            tone="success"
            role="status"
            title={t('signWaivers.done.title', {
              name: waiverTitle(done.waiver, t),
            })}
          >
            <p>
              {done.result.expiresOn
                ? t('signWaivers.done.ends', {
                    date: formatDate(done.result.expiresOn),
                  })
                : t('signWaivers.done.noEnd')}
            </p>
          </Notice>
          {pdf && (
            <div>
              <a className="pw-button pw-button--plain" href={pdf} download>
                <Icon name="down" />
                <span className="pw-button__label">
                  {t('signWaivers.done.download')}
                </span>
              </a>
            </div>
          )}
        </div>
      </Page>
    );
  }

  if (open) {
    return (
      <Page {...header} width="measure">
        <div className="pw-sign-waivers">
          {backToList}
          <SignWaiverForm
            key={`${waiverKey(open)}-${open.textDigest}`}
            client={client}
            waiver={open}
            onNewVersion={setOpen}
            onSigned={result => {
              setDone({ waiver: open, result });
              setOpen(null);
              setToSign(current => ({
                ...current,
                rows: current.rows.filter(
                  w => waiverKey(w) !== waiverKey(open)
                ),
              }));
              reloadSigned();
            }}
          />
        </div>
      </Page>
    );
  }

  const toSignColumns: TableColumn<WaiverToSign>[] = [
    {
      id: 'waiver',
      header: t('signWaivers.column.waiver'),
      rowHeader: true,
      cell: waiver => {
        const id = `pw-sign-waivers-row-${waiverKey(waiver)}`;
        return (
          <div className="pw-sign-waivers__name">
            <LinkButton
              id={id}
              icon="chevron"
              iconPosition="end"
              label={waiverTitle(waiver, t)}
              aria-label={t('signWaivers.open.label', {
                name: waiverTitle(waiver, t),
                person: waiver.forContactName,
              })}
              onClick={() => {
                returnFocus.current = id;
                setOpen(waiver);
              }}
            />
            <span className="pw-sign-waivers__meta">
              {t('signWaivers.version', { version: waiver.version })}
            </span>
          </div>
        );
      },
    },
    {
      id: 'for',
      header: t('signWaivers.column.for'),
      cell: waiver => waiver.forContactName,
    },
    {
      id: 'signer',
      header: t('signWaivers.column.signer'),
      cell: waiver =>
        waiver.guardianSigning ? (
          <StatusBadge tone="info" label={t('signWaivers.signer.guardian')} />
        ) : (
          t('signWaivers.signer.you')
        ),
    },
  ];

  const signedColumns: TableColumn<SignedWaiverView>[] = [
    {
      id: 'waiver',
      header: t('signWaivers.column.waiver'),
      rowHeader: true,
      cell: row => (
        <div className="pw-sign-waivers__name">
          <span>{row.templateName}</span>
          <span className="pw-sign-waivers__meta">
            {t('signWaivers.version', { version: row.version })}
          </span>
        </div>
      ),
    },
    {
      id: 'for',
      header: t('signWaivers.column.for'),
      cell: row => row.forContactName,
    },
    {
      id: 'signedOn',
      header: t('signWaivers.column.signedOn'),
      cell: row => formatDate(row.signedOn),
    },
    {
      id: 'ends',
      header: t('signWaivers.column.ends'),
      cell: row => (
        <div className="pw-sign-waivers__name">
          <span>
            {row.expiresOn
              ? formatDate(row.expiresOn)
              : t('signWaivers.ends.never')}
          </span>
          {row.expiresSoon && (
            <StatusBadge tone="warning" label={t('signWaivers.ends.soon')} />
          )}
        </div>
      ),
    },
    {
      id: 'status',
      header: t('signWaivers.column.status'),
      cell: row => {
        const badge = statusBadge(row.status);
        return <StatusBadge tone={badge.tone} label={t(badge.key)} />;
      },
    },
    {
      id: 'copy',
      header: t('signWaivers.column.copy'),
      align: 'end',
      cell: row => {
        const pdf = safeDownloadUrl(row.signedPdf?.downloadUrl);
        if (!pdf) return t('signWaivers.download.none');
        return (
          <a
            className="pw-button pw-button--plain"
            href={pdf}
            download
            aria-label={t('signWaivers.download.label', {
              name: row.templateName,
            })}
          >
            <Icon name="down" />
            <span className="pw-button__label">
              {t('signWaivers.download')}
            </span>
          </a>
        );
      },
    },
  ];

  return (
    <Page {...header}>
      <div className="pw-sign-waivers">
        <div
          className="pw-sign-waivers__views"
          role="group"
          aria-label={t('signWaivers.view.label')}
        >
          <Button
            icon="waiver"
            label={t('signWaivers.view.toSign')}
            aria-pressed={view === 'toSign'}
            onClick={() => setView('toSign')}
          />
          <Button
            icon="check"
            label={t('signWaivers.view.signed')}
            aria-pressed={view === 'signed'}
            onClick={() => setView('signed')}
          />
        </div>
        {view === 'toSign' ? (
          <div>
            <Table
              caption={plural('signWaivers.toSign.caption', toSign.rows.length)}
              columns={toSignColumns}
              rows={toSignShown}
              rowKey={waiverKey}
              state={toSign.state}
              emptyMessage={t('signWaivers.toSign.empty')}
              emptyAction={
                <Button
                  icon="check"
                  label={t('signWaivers.toSign.emptyAction')}
                  onClick={() => setView('signed')}
                />
              }
              errorMessage={toSign.error ? t(toSign.error) : undefined}
              onRetry={reloadToSign}
            />
            <Pager
              page={Math.min(toSignPage, toSignPages)}
              pages={toSignPages}
              onPage={setToSignPage}
            />
          </div>
        ) : (
          <div>
            <Table
              caption={plural('signWaivers.signed.caption', signed.rows.length)}
              columns={signedColumns}
              rows={signedShown}
              rowKey={row => row.acceptanceId}
              state={signed.state}
              emptyMessage={t('signWaivers.signed.empty')}
              emptyAction={
                <Button
                  icon="waiver"
                  label={t('signWaivers.signed.emptyAction')}
                  onClick={() => setView('toSign')}
                />
              }
              errorMessage={signed.error ? t(signed.error) : undefined}
              onRetry={reloadSigned}
            />
            <Pager
              page={Math.min(signedPage, signedPages)}
              pages={signedPages}
              onPage={setSignedPage}
            />
          </div>
        )}
      </div>
    </Page>
  );
}

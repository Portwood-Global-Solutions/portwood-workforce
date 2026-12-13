import {
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
  type FormEvent,
} from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import { usePortalClient, useSessionStore } from '@/api/ApiProvider';
import { SIGN_IN_PATH, useSession } from '@/portal/session';
import type { PortalClient, SwapOffer } from '@/api/generated';
import { useI18n } from '@/i18n';
import { Button, Heading, Notice, SelectField, TextAreaField } from '@/ui';
import {
  OFFER_KEY,
  SIGNED_OUT,
  SORT_KEYS,
  cleanId,
  labelOf,
  localTime,
  messageFor,
  pageCount,
  pageOf,
  sortOffers,
  tabStore,
  type SortKey,
} from './swapAShift';
import './swapAShift.css';

/** The note holds at most 255 characters (Shift Swap Note). */
const NOTE_MAX = 255;

export interface SwapAShiftProps {
  /** The generated portal client, on the mock or the fetch transport. */
  client: PortalClient;
  /** True when the portal holds a session for this tab. */
  signedIn: boolean;
  /** The person's own booking to offer, from My schedule ({{site}}/#/swaps?offer=...), if any. */
  offer?: string | null;
  /** Goes to the Sign in page. */
  onSignIn: () => void;
  /** Clears the stored session after an answer says it is gone (a 401). */
  onSessionExpired: () => void;
}

type Notice =
  { tone: 'success'; text: string } | { tone: 'danger'; labelKey: string };

/**
 * The page's own props. Each one the portal leaves out comes from the portal
 * (see PortalSwapAShift); tests pass them to run the page on its own.
 */
export type SwapAShiftScreenProps = Partial<SwapAShiftProps>;

/**
 * {{site}}/#/swaps in the portal: the portal's client, this tab's session,
 * Sign in at SIGN_IN_PATH, and the booking from ?offer=. Props given here
 * override them.
 */
export function SwapAShiftScreen(props: SwapAShiftScreenProps) {
  const { client, signedIn, onSignIn, onSessionExpired } = props;
  if (client && signedIn !== undefined && onSignIn && onSessionExpired) {
    return (
      <SwapAShift
        {...props}
        client={client}
        signedIn={signedIn}
        onSignIn={onSignIn}
        onSessionExpired={onSessionExpired}
      />
    );
  }
  return <PortalSwapAShift {...props} />;
}

/** The page wired to the portal around it. */
function PortalSwapAShift(overrides: SwapAShiftScreenProps) {
  const portalClient = usePortalClient();
  const store = useSessionStore();
  const session = useSession(store);
  const navigate = useNavigate();
  const [search] = useSearchParams();
  const goToSignIn = useCallback(
    () => void navigate(SIGN_IN_PATH, { replace: true }),
    [navigate]
  );
  // The client already clears the session on PW_Error_Not_Authorized; this
  // also covers an answer that never reached it.
  const forgetSession = useCallback(() => store.clear(), [store]);
  return (
    <SwapAShift
      {...overrides}
      client={overrides.client ?? portalClient}
      signedIn={overrides.signedIn ?? session !== null}
      offer={overrides.offer ?? search.get('offer')}
      onSignIn={overrides.onSignIn ?? goToSignIn}
      onSessionExpired={overrides.onSessionExpired ?? forgetSession}
    />
  );
}

/** {{site}}/#/swaps: offer a shift you cannot make, take one someone else offers, or take your offer back. */
export function SwapAShift({
  client,
  signedIn,
  offer: linkOffer,
  onSignIn,
  onSessionExpired,
}: SwapAShiftProps) {
  const i18n = useI18n();
  const { t } = i18n;
  const [bookingId] = useState(
    () => cleanId(linkOffer) ?? cleanId(tabStore()?.getItem(OFFER_KEY))
  );
  const [signedOut, setSignedOut] = useState(!signedIn);
  const [note, setNote] = useState('');
  const [mine, setMine] = useState<SwapOffer | null>(null);
  const [offers, setOffers] = useState<SwapOffer[] | null>(null);
  const [loadFailed, setLoadFailed] = useState<string | null>(null);
  const [reload, setReload] = useState(0);
  const [sort, setSort] = useState<SortKey>('soonest');
  const [page, setPage] = useState(1);
  const [busy, setBusy] = useState<string | null>(null);
  const [message, setMessage] = useState<Notice | null>(null);

  const fail = (error: unknown) => {
    const labelKey = labelOf(error);
    if (labelKey === SIGNED_OUT) {
      if (bookingId) tabStore()?.setItem(OFFER_KEY, bookingId);
      setSignedOut(true);
      onSessionExpired();
    }
    return labelKey;
  };
  // The list load reads the latest fail without loading again when the page re-renders.
  const failRef = useRef(fail);
  useEffect(() => {
    failRef.current = fail;
  });

  // With no session, keep the booking for after sign-in, then go to Sign in.
  useEffect(() => {
    if (signedIn) return;
    if (bookingId) tabStore()?.setItem(OFFER_KEY, bookingId);
    onSignIn();
  }, [signedIn, onSignIn, bookingId]);

  useEffect(() => {
    if (!signedIn) return undefined;
    let active = true;
    client.swaps
      .listSwapOffers()
      .then(found => {
        if (!active) return;
        setOffers(found);
        setLoadFailed(null);
      })
      .catch((error: unknown) => {
        if (active) setLoadFailed(failRef.current(error));
      });
    return () => {
      active = false;
    };
  }, [client, signedIn, reload]);

  const sorted = useMemo(() => sortOffers(offers ?? [], sort), [offers, sort]);
  const pages = pageCount(sorted.length);
  const current = Math.min(page, pages);
  const shown = pageOf(sorted, current);

  const when = (iso: string) =>
    t('swaps.portal.whenAt', {
      date: i18n.formatDate(new Date(iso)),
      time: i18n.formatTime(localTime(iso)),
    });

  const run = async (key: string, work: () => Promise<void>) => {
    setBusy(key);
    setMessage(null);
    try {
      await work();
    } catch (error: unknown) {
      setMessage({ tone: 'danger', labelKey: fail(error) });
    } finally {
      setBusy(null);
    }
  };

  const offerShift = (event: FormEvent) => {
    event.preventDefault();
    if (!bookingId) return;
    void run('offer', async () => {
      const offered = await client.swaps.offerMyShift({
        assignmentId: bookingId,
        note: note.trim() || null,
      });
      tabStore()?.removeItem(OFFER_KEY);
      setMine(offered);
      setMessage({ tone: 'success', text: t('swaps.portal.offer.done') });
    });
  };

  const withdraw = (swapId: string) =>
    run('withdraw', async () => {
      const back = await client.swaps.withdrawMyOffer({ swapId });
      setMine(back);
      setMessage({ tone: 'success', text: t('swaps.portal.offer.withdrawn') });
    });

  const claim = (swap: SwapOffer) =>
    run(swap.swapId, async () => {
      const taken = await client.swaps.claimSwap({ swapId: swap.swapId });
      setOffers(prev => (prev ?? []).filter(o => o.swapId !== swap.swapId));
      setMessage({
        tone: 'success',
        text: t(
          taken.status === 'Approved'
            ? 'swaps.portal.approved'
            : 'swaps.portal.claimed',
          { shift: taken.shiftName }
        ),
      });
    });

  const shownMessage = message && (
    <Notice
      tone={message.tone}
      role={message.tone === 'danger' ? 'alert' : 'status'}
    >
      {message.tone === 'danger'
        ? t(messageFor(message.labelKey))
        : message.text}
    </Notice>
  );

  if (signedOut) {
    return (
      <main id="pw-main" className="pw-swap">
        <Heading level={1}>{t('swaps.portal.title')}</Heading>
        {shownMessage}
        <Notice tone="info">{t('swaps.portal.signIn.needed')}</Notice>
        <Button
          variant="go"
          icon="next"
          label={t('swaps.portal.signIn.go')}
          onClick={onSignIn}
        />
      </main>
    );
  }

  return (
    <main id="pw-main" className="pw-swap">
      <Heading level={1}>{t('swaps.portal.title')}</Heading>
      <p className="pw-muted">{t('swaps.portal.intro')}</p>
      {shownMessage}

      {bookingId && (
        <section className="pw-swap__offer" aria-labelledby="pw-swap-offer">
          <Heading level={2} id="pw-swap-offer">
            {t('swaps.portal.offer.heading')}
          </Heading>
          {mine ? (
            <>
              <p>{mine.shiftName}</p>
              <p>{when(mine.startsAt)}</p>
              {mine.status === 'Offered' && (
                <Button
                  icon="close"
                  label={t('swaps.portal.offer.withdraw')}
                  busy={busy === 'withdraw'}
                  busyLabel={t('swaps.portal.saving')}
                  onClick={() => void withdraw(mine.swapId)}
                />
              )}
            </>
          ) : (
            <form noValidate onSubmit={offerShift}>
              <p className="pw-muted">{t('swaps.portal.offer.hint')}</p>
              <TextAreaField
                name="note"
                label={t('swaps.portal.offer.note')}
                hint={t('swaps.portal.offer.noteHint')}
                value={note}
                onChange={setNote}
                maxLength={NOTE_MAX}
                rows={2}
              />
              <Button
                type="submit"
                variant="go"
                icon="repeat"
                label={t('swaps.portal.offer.send')}
                busy={busy === 'offer'}
                busyLabel={t('swaps.portal.saving')}
              />
            </form>
          )}
        </section>
      )}

      <section aria-labelledby="pw-swap-list">
        <Heading level={2} id="pw-swap-list">
          {t('swaps.portal.list.heading')}
        </Heading>
        {loadFailed && (
          <Notice tone="danger" role="alert">
            <p>{t(messageFor(loadFailed))}</p>
            <Button
              icon="retry"
              label={t('swaps.portal.list.retry')}
              onClick={() => setReload(n => n + 1)}
            />
          </Notice>
        )}
        {!loadFailed && offers === null && (
          <p role="status">{t('swaps.portal.list.loading')}</p>
        )}
        {offers !== null && (
          <>
            <div className="pw-swap__bar">
              <p role="status" className="pw-muted">
                {i18n.plural('swaps.portal.count', offers.length)}
              </p>
              <SelectField
                name="sort"
                label={t('swaps.portal.sort')}
                value={sort}
                options={SORT_KEYS.map(key => ({
                  value: key,
                  label: t(`swaps.portal.sort.${key}`),
                }))}
                onChange={value => {
                  if (value) setSort(value as SortKey);
                  setPage(1);
                }}
              />
            </div>
            {offers.length === 0 && <p>{t('swaps.portal.list.empty')}</p>}
            <ul className="pw-swap__list">
              {shown.map(swap => (
                <li key={swap.swapId} className="pw-swap__item">
                  <Heading level={3}>{swap.shiftName}</Heading>
                  <p>{when(swap.startsAt)}</p>
                  <p className="pw-muted">
                    {t('swaps.portal.offeredBy', { name: swap.offeredByName })}
                  </p>
                  {swap.note && <p>{swap.note}</p>}
                  <Button
                    variant="go"
                    icon="check"
                    label={t('swaps.portal.claim')}
                    aria-label={t('swaps.portal.claimFor', {
                      shift: swap.shiftName,
                      when: when(swap.startsAt),
                    })}
                    busy={busy === swap.swapId}
                    busyLabel={t('swaps.portal.saving')}
                    onClick={() => void claim(swap)}
                  />
                </li>
              ))}
            </ul>
            {pages > 1 && (
              <nav
                className="pw-swap__bar"
                aria-label={t('swaps.portal.pages')}
              >
                <Button
                  icon="back"
                  label={t('swaps.portal.pagePrevious')}
                  disabled={current <= 1}
                  onClick={() => setPage(current - 1)}
                />
                <span>
                  {t('swaps.portal.pageStatus', { page: current, pages })}
                </span>
                <Button
                  icon="next"
                  iconPosition="end"
                  label={t('swaps.portal.pageNext')}
                  disabled={current >= pages}
                  onClick={() => setPage(current + 1)}
                />
              </nav>
            )}
          </>
        )}
      </section>
    </main>
  );
}

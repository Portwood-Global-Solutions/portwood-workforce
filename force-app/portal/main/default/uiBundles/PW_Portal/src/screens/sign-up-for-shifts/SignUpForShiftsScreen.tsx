import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import type { OpenShiftView, PortalClient } from '@/api/generated';
import { usePortalClient, useSessionStore } from '@/api/ApiProvider';
import { SIGN_IN_PATH, useSession } from '@/portal/session';
import { useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  HowItWorks,
  LinkButton,
  Notice,
  Page,
  SelectField,
  Table,
  type TableColumn,
} from '@/ui';
import { ShiftDetails, type GroupMember } from './ShiftDetails';
import {
  errorKey,
  isSignedOut,
  pageCount,
  pageOf,
  PAGE_SIZE,
  shiftDay,
  shiftHours,
  sortShifts,
  type SortOrder,
} from './shiftList';
import {
  forgetStoredLink,
  readShiftLink,
  storedLink,
  type ShiftLink,
} from './shiftLink';
import './sign-up.css';

export type { GroupMember } from './ShiftDetails';

export interface SignUpForShiftsProps {
  /** The generated portal client, on the mock or the fetch transport. */
  client: PortalClient;
  /** True when the portal holds a session for this tab. */
  signedIn: boolean;
  /** Goes to the Sign in page. */
  onSignIn: () => void;
  /** Clears the stored session after an answer says it is gone (a 401). */
  onSessionExpired: () => void;
  /** People a group leader or household manager may sign up; empty for everyone else. */
  members?: readonly GroupMember[];
  pageSize?: number;
  /** The shift an email link names (#/shifts?shift=…&on=…); null shows the page as usual. */
  link?: ShiftLink | null;
}

type List =
  | { state: 'loading' }
  | { state: 'ready'; shifts: OpenShiftView[] }
  | { state: 'failed'; key: MessageKey };

const NO_MEMBERS: readonly GroupMember[] = [];

/**
 * The page's own props. Each one the portal leaves out comes from the portal
 * (see SignUpForShiftsScreen); tests pass them to run the page on its own.
 */
export type SignUpForShiftsScreenProps = Partial<SignUpForShiftsProps>;

/**
 * {{site}}/#/shifts in the portal: the portal's client and this tab's
 * session, and Sign in at SIGN_IN_PATH. Props given here override them.
 */
export function SignUpForShiftsScreen(props: SignUpForShiftsScreenProps) {
  const { client, signedIn, onSignIn, onSessionExpired } = props;
  if (client && signedIn !== undefined && onSignIn && onSessionExpired) {
    return (
      <SignUpForShifts
        {...props}
        client={client}
        signedIn={signedIn}
        onSignIn={onSignIn}
        onSessionExpired={onSessionExpired}
      />
    );
  }
  return <PortalSignUpForShifts {...props} />;
}

/** The page wired to the portal around it. */
function PortalSignUpForShifts(overrides: SignUpForShiftsScreenProps) {
  const portalClient = usePortalClient();
  const store = useSessionStore();
  const session = useSession(store);
  const navigate = useNavigate();
  const [search] = useSearchParams();
  const [link] = useState(
    () => readShiftLink(search.get('shift'), search.get('on')) ?? storedLink()
  );
  useEffect(() => forgetStoredLink(), []);
  const goToSignIn = useCallback(
    () => void navigate(SIGN_IN_PATH, { replace: true }),
    [navigate]
  );
  // The client already clears the session on PW_Error_Not_Authorized; this
  // also covers an answer that never reached it.
  const forgetSession = useCallback(() => store.clear(), [store]);
  return (
    <SignUpForShifts
      {...overrides}
      client={overrides.client ?? portalClient}
      link={overrides.link !== undefined ? overrides.link : link}
      signedIn={overrides.signedIn ?? session !== null}
      onSignIn={overrides.onSignIn ?? goToSignIn}
      onSessionExpired={overrides.onSessionExpired ?? forgetSession}
    />
  );
}

/** {{site}}/#/shifts: open shifts, one shift's details, and signing up. */
export function SignUpForShifts({
  client,
  signedIn,
  onSignIn,
  onSessionExpired,
  members = NO_MEMBERS,
  pageSize = PAGE_SIZE,
  link: emailLink = null,
}: SignUpForShiftsProps) {
  const { t, plural, locale } = useI18n();
  const [list, setList] = useState<List>({ state: 'loading' });
  const [order, setOrder] = useState<SortOrder>('soonest');
  const [page, setPage] = useState(1);
  const [open, setOpen] = useState<OpenShiftView | null>(null);
  const [signedOut, setSignedOut] = useState(!signedIn);
  const [reload, setReload] = useState(0);
  const [link, setLink] = useState(emailLink);
  const [gone, setGone] = useState<string | null>(null);
  const [fromLink, setFromLink] = useState(false);
  const returnFocus = useRef<string | null>(null);
  const firstRender = useRef(true);

  const endSession = useCallback(() => {
    setSignedOut(true);
    onSessionExpired();
  }, [onSessionExpired]);

  useEffect(() => {
    if (!signedIn) onSignIn();
  }, [signedIn, onSignIn]);

  useEffect(() => {
    if (!signedIn) return undefined;
    let live = true;
    client.shiftGeneration
      .listOpenShifts({
        query: {
          range: link ? { startDate: link.day, endDate: link.day } : null,
          programIds: [],
          chapterIds: [],
        },
      })
      .then(shifts => {
        if (!live) return;
        setList({ state: 'ready', shifts });
        if (!link) return;
        // A full shift counts as gone: the email asked for a free spot.
        const named = shifts.find(shift => shift.shiftId === link.shiftId);
        if (named && !(named.spotsLeft != null && named.spotsLeft <= 0)) {
          setFromLink(true);
          setOpen(named);
        } else {
          setGone(link.shiftId);
        }
      })
      .catch((caught: unknown) => {
        if (!live) return;
        if (isSignedOut(caught)) endSession();
        setList({ state: 'failed', key: errorKey(caught) });
      });
    return () => {
      live = false;
    };
  }, [client, signedIn, endSession, reload, link]);

  // Keyboard users land on the title of the shift they opened, then back on
  // its row. Nothing moves when the page first opens.
  useEffect(() => {
    if (firstRender.current) {
      firstRender.current = false;
      return;
    }
    const target = open
      ? document.querySelector<HTMLElement>('.pw-signup h1')
      : returnFocus.current
        ? document.getElementById(returnFocus.current)
        : null;
    target?.focus();
  }, [open]);

  const sorted = useMemo(
    () =>
      list.state === 'ready'
        ? sortShifts(
            list.shifts.filter(shift => shift.shiftId !== gone),
            order
          )
        : [],
    [list, order, gone]
  );
  const pages = pageCount(sorted.length, pageSize);
  const current = Math.min(page, pages);
  const rows = pageOf(sorted, current, pageSize);
  const again = () => {
    setList({ state: 'loading' });
    setReload(count => count + 1);
  };
  const seeAll = () => {
    setLink(null);
    setGone(null);
    setFromLink(false);
    setPage(1);
    setList({ state: 'loading' });
  };

  if (signedOut) {
    return (
      <div className="pw-signup">
        <Page
          title={t('signUp.title')}
          eyebrow={t('signUp.eyebrow')}
          icon="calendar"
          intro={t('signUp.signIn.needed')}
        >
          {list.state === 'failed' && (
            <Notice tone="danger" role="alert">
              {t(list.key)}
            </Notice>
          )}
          <div>
            <Button
              variant="go"
              icon="next"
              iconPosition="end"
              label={t('signUp.signIn.action')}
              onClick={onSignIn}
            />
          </div>
        </Page>
      </div>
    );
  }

  if (open) {
    return (
      <div className="pw-signup">
        <Page
          title={open.roleName}
          eyebrow={t('signUp.title')}
          icon="calendar"
          intro={t('signUp.details.intro')}
          width="measure"
        >
          <div>
            <LinkButton
              action="back"
              icon="back"
              label={t('signUp.details.back')}
              onClick={() => {
                setFromLink(false);
                setOpen(null);
              }}
            />
          </div>
          <ShiftDetails
            client={client}
            shift={open}
            members={members}
            onSignedOut={endSession}
            focusSignUp={fromLink}
          />
        </Page>
      </div>
    );
  }

  const columns: TableColumn<OpenShiftView>[] = [
    {
      id: 'shift',
      header: t('signUp.column.shift'),
      rowHeader: true,
      cell: shift => (
        <span className="pw-signup__cell">
          <LinkButton
            id={`pw-signup-row-${shift.shiftId}`}
            icon="chevron"
            iconPosition="end"
            label={shift.roleName}
            onClick={() => {
              returnFocus.current = `pw-signup-row-${shift.shiftId}`;
              setOpen(shift);
            }}
          />
          <span className="pw-signup__meta">{shift.programName}</span>
        </span>
      ),
    },
    {
      id: 'when',
      header: t('signUp.column.when'),
      cell: shift => (
        <span className="pw-signup__cell">
          <span>{shiftDay(shift.startsAt, locale)}</span>
          <span className="pw-signup__meta">
            {shiftHours(shift.startsAt, shift.endsAt, locale)}
          </span>
        </span>
      ),
    },
    {
      id: 'where',
      header: t('signUp.column.where'),
      cell: shift => shift.locationName ?? t('signUp.place.none'),
    },
    {
      id: 'spots',
      header: t('signUp.column.spots'),
      align: 'end',
      cell: shift =>
        shift.spotsLeft == null
          ? t('signUp.spots.noLimit')
          : plural('signUp.spotsLeft', shift.spotsLeft),
    },
  ];

  return (
    <div className="pw-signup">
      <Page
        title={t('signUp.title')}
        eyebrow={t('signUp.eyebrow')}
        icon="calendar"
        intro={t('signUp.intro')}
      >
        {link && (
          <Notice
            tone={gone ? 'warning' : 'info'}
            role={gone ? 'alert' : undefined}
          >
            <span className="pw-signup__day">
              <span>
                {gone
                  ? t('signUp.link.gone')
                  : t('signUp.link.day', {
                      day: shiftDay(`${link.day}T12:00:00`, locale),
                    })}
              </span>
              <LinkButton
                icon="next"
                iconPosition="end"
                label={t('signUp.link.all')}
                onClick={seeAll}
              />
            </span>
          </Notice>
        )}
        <HowItWorks
          title={t('signUp.guide.title')}
          steps={[
            t('signUp.guide.pick'),
            t('signUp.guide.signUp'),
            t('signUp.guide.full'),
          ]}
        />
        <div className="pw-signup__toolbar">
          <SelectField
            name="sort"
            required
            label={t('signUp.sort.label')}
            value={order}
            onChange={value => {
              setOrder(value === 'latest' ? 'latest' : 'soonest');
              setPage(1);
            }}
            options={[
              { value: 'soonest', label: t('signUp.sort.soonest') },
              { value: 'latest', label: t('signUp.sort.latest') },
            ]}
          />
        </div>
        <div>
          <Table
            caption={
              list.state === 'ready'
                ? t('signUp.list.captionCount', { count: sorted.length })
                : t('signUp.list.caption')
            }
            columns={columns}
            rows={rows}
            rowKey={shift => shift.shiftId}
            state={
              list.state === 'ready'
                ? 'ready'
                : list.state === 'loading'
                  ? 'loading'
                  : 'error'
            }
            emptyMessage={t('signUp.list.empty')}
            emptyAction={
              <Button
                icon="retry"
                label={t('signUp.list.emptyAction')}
                onClick={again}
              />
            }
            errorMessage={list.state === 'failed' ? t(list.key) : undefined}
            onRetry={again}
          />
          {pages > 1 && (
            <nav
              aria-label={t('signUp.page.label')}
              className="pw-signup__pager"
            >
              <Button
                icon="back"
                label={t('signUp.page.previous')}
                disabled={current <= 1}
                onClick={() => setPage(current - 1)}
              />
              <span role="status">
                {t('signUp.page.status', { page: current, pages })}
              </span>
              <Button
                icon="next"
                iconPosition="end"
                label={t('signUp.page.next')}
                disabled={current >= pages}
                onClick={() => setPage(current + 1)}
              />
            </nav>
          )}
        </div>
      </Page>
    </div>
  );
}

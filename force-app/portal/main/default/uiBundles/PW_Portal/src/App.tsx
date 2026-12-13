/**
 * SPIKE ONLY: one screen that proves the questions in docs/decisions/0001-portal-framework.md.
 * Strings are inline because the message catalog does not exist yet; the real portal takes
 * every string from src/i18n and every control from src/ui.
 */
import { useEffect, useState, type FormEvent } from 'react';
import {
  listPublishedOpportunities,
  signIn,
  whoAmI,
  type Identity,
  type Opportunity,
} from './api/spikeClient';
import { takeSessionKey } from './session';

type Load<T> = { state: 'loading' } | { state: 'ready'; value: T } | { state: 'failed'; message: string };

function pageKind(): string {
  return document.querySelector('meta[name="pw-page"]')?.getAttribute('content') ?? 'home';
}

function describe(error: unknown): string {
  return error instanceof Error ? error.message : 'Something went wrong.';
}

export function App() {
  const [opportunities, setOpportunities] = useState<Load<Opportunity[]>>({ state: 'loading' });
  const [identity, setIdentity] = useState<Load<Identity>>({ state: 'loading' });

  useEffect(() => {
    listPublishedOpportunities()
      .then((value) => {
        performance.mark('pw-opportunities-ready');
        setOpportunities({ state: 'ready', value });
      })
      .catch((error: unknown) => setOpportunities({ state: 'failed', message: describe(error) }));
    whoAmI(takeSessionKey())
      .then((value) => setIdentity({ state: 'ready', value }))
      .catch((error: unknown) => setIdentity({ state: 'failed', message: describe(error) }));
  }, []);

  return (
    <main className="pw-page">
      <header>
        <h1>Volunteer with us</h1>
        <p className="pw-note">Portwood Workforce portal spike. Page: {pageKind()}</p>
      </header>
      <IdentityPanel identity={identity} />
      <section aria-labelledby="pw-opps-title">
        <h2 id="pw-opps-title">Open opportunities</h2>
        <OpportunityList opportunities={opportunities} />
      </section>
    </main>
  );
}

function OpportunityList({ opportunities }: { opportunities: Load<Opportunity[]> }) {
  if (opportunities.state === 'loading') {
    return <p role="status">Loading…</p>;
  }
  if (opportunities.state === 'failed') {
    return (
      <p role="alert" data-testid="pw-opps-error">
        Could not load opportunities: {opportunities.message}
      </p>
    );
  }
  return (
    <ul data-testid="pw-opps">
      {opportunities.value.map((item) => (
        <li key={`${item.title}-${item.startsOn ?? ''}`} data-testid="pw-opp">
          <strong>{item.title}</strong>
          <span>{item.startsOn ?? 'Date to be set'}</span>
          <span>{item.location ?? ''}</span>
        </li>
      ))}
    </ul>
  );
}

function IdentityPanel({ identity }: { identity: Load<Identity> }) {
  if (identity.state === 'loading') {
    return <p role="status">Checking who you are…</p>;
  }
  if (identity.state === 'failed') {
    return (
      <p role="alert" data-testid="pw-identity-error">
        Could not check who you are: {identity.message}
      </p>
    );
  }
  const who = identity.value;
  if (!who.signedIn) {
    return (
      <section aria-labelledby="pw-signin-title" data-testid="pw-identity" data-mode="none">
        <h2 id="pw-signin-title">You are browsing as a guest</h2>
        <SignInForm />
      </section>
    );
  }
  return (
    <section data-testid="pw-identity" data-mode={who.mode} data-contact-id={who.contactId ?? ''}>
      <h2>Hello, {who.firstName ?? 'volunteer'}</h2>
      <p>
        Signed in ({who.mode === 'small' ? 'magic link' : 'site login'}). Contact: <code>{who.contactId}</code>
      </p>
    </section>
  );
}

function SignInForm() {
  const [username, setUsername] = useState('');
  const [password, setPassword] = useState('');
  const [error, setError] = useState('');

  const submit = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    setError('');
    signIn(username, password)
      .then((result) => {
        if (result.ok && result.redirectUrl) {
          window.location.assign(result.redirectUrl);
        } else {
          setError('That username and password did not work.');
        }
      })
      .catch((err: unknown) => setError(describe(err)));
  };

  return (
    <form onSubmit={submit} aria-label="Sign in with a site login">
      <label htmlFor="pw-username">Username</label>
      <input id="pw-username" autoComplete="username" value={username} onChange={(e) => setUsername(e.target.value)} />
      <label htmlFor="pw-password">Password</label>
      <input
        id="pw-password"
        type="password"
        autoComplete="current-password"
        value={password}
        onChange={(e) => setPassword(e.target.value)}
      />
      <button type="submit">Sign in</button>
      {error ? (
        <p role="alert" data-testid="pw-signin-error">
          {error}
        </p>
      ) : null}
    </form>
  );
}

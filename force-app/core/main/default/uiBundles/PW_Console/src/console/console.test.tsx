import { screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import { routes } from '@/routes';
import { renderRoutes } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import {
  createMemoryDraftAdapter,
  createMockWizardAdapters,
  createStaticCustomFieldsAdapter,
} from '@/wizard';
import { mockRequiredShiftFields } from '@/demo/shiftScheduleMock';
import { readSfdcEnv } from '@/host/sfdcEnv';
import {
  CONSOLE_ORG_PATH,
  CONSOLE_ROUTES,
  consoleDeepLink,
  consoleScreenKeys,
} from './consoleUrls';
import {
  createConsoleHelpAdapter,
  createConsoleWizardAdapters,
} from './services';

describe('Console URLs', () => {
  it('gives every route a hash deep link', () => {
    expect(CONSOLE_ORG_PATH).toBe('/app/c__PW_Console');
    expect(consoleDeepLink(CONSOLE_ROUTES.newShiftScheduleDemo)).toBe(
      '/app/c__PW_Console#/demo/new-shift-schedule'
    );
    expect(consoleDeepLink('shifts/new')).toBe(
      '/app/c__PW_Console#/shifts/new'
    );
    expect(consoleScreenKeys('/')).toEqual([
      '/app/c__PW_Console#/',
      '{{org}}/app/c__PW_Console#/',
      '#/',
    ]);
  });

  it('reads what Salesforce tells the bundle', () => {
    expect(
      readSfdcEnv({ SFDC_ENV: { orgUrl: 'https://acme.lightning.force.com' } })
        .orgUrl
    ).toBe('https://acme.lightning.force.com');
    expect(readSfdcEnv({})).toEqual({});
  });

  it('builds the help index into the bundle', async () => {
    const help = createConsoleHelpAdapter();
    const index = await help.loadIndex();
    expect(index.version).toBe(1);
    expect(Object.keys(index.articles).length).toBeGreaterThan(0);
  });

  it('runs the demo on mock services', async () => {
    const adapters = createConsoleWizardAdapters();
    expect(
      await adapters.customFields.getRequiredFields({
        objectApiName: 'PW_Shift__c',
      })
    ).toHaveLength(1);
    expect(await adapters.drafts.listDrafts()).toEqual([]);
  });
});

describe('Console', () => {
  const wizardAdapters = () =>
    createMockWizardAdapters({
      drafts: createMemoryDraftAdapter(),
      customFields: createStaticCustomFieldsAdapter({
        PW_Shift__c: mockRequiredShiftFields,
      }),
    });

  it('opens on Home with the demo wizard and an empty drafts list', async () => {
    renderRoutes(routes, { wizardAdapters: wizardAdapters() });
    expect(
      screen.getByRole('heading', { level: 1, name: 'Home' })
    ).toBeInTheDocument();
    expect(
      await screen.findByText('You have nothing left to finish.')
    ).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: 'New shift schedule' })
    ).toHaveAttribute('href', '/demo/new-shift-schedule');
    await expectNoAxeViolations();
  });

  it('saves a draft on Stop, lists it on Home, and picks it up again', async () => {
    const user = userEvent.setup();
    const { router } = renderRoutes(routes, {
      wizardAdapters: wizardAdapters(),
      route: '/demo/new-shift-schedule',
    });
    expect(
      await screen.findByRole('heading', {
        level: 2,
        name: 'Which program is this for?',
      })
    ).toBeInTheDocument();
    await user.click(await screen.findByRole('button', { name: 'Next' }));
    await screen.findByRole('radio', { name: 'Pack food boxes' });
    await user.click(screen.getByRole('button', { name: 'Stop' }));
    await waitFor(() => expect(router.state.location.pathname).toBe('/'));
    expect(
      await screen.findByText('Saved. You can finish it later from Home.')
    ).toBeInTheDocument();
    expect(await screen.findByText(/Food Pantry/)).toBeInTheDocument();
    await user.click(screen.getByRole('link', { name: 'Finish it' }));
    expect(
      await screen.findByRole('radio', { name: 'Pack food boxes' })
    ).toBeChecked();
    expect(router.state.location.search).toBe('?draft=draft-1');
  });

  it('starts fresh when a draft link is old', async () => {
    renderRoutes(routes, {
      wizardAdapters: wizardAdapters(),
      route: '/demo/new-shift-schedule?draft=gone',
    });
    expect(
      await screen.findByRole('heading', {
        level: 2,
        name: 'Which program is this for?',
      })
    ).toBeInTheDocument();
  });

  it('shows a plain page for an unknown route', async () => {
    renderRoutes(routes, { route: '/nope' });
    expect(screen.getByRole('heading', { level: 1 })).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'Go to Home' })).toHaveAttribute(
      'href',
      '/'
    );
  });
});

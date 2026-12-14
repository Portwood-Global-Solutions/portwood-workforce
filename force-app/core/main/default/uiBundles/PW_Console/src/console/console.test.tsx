import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import { createConsoleRoutes, routes } from '@/routes';
import { PwApiError } from '@/api/generated';
import { createTranslator } from '@/i18n';
import { NEW_SHIFT_SCHEDULE_ID } from '@/demo/newShiftSchedule';
import type { ConsoleScreenRoute } from './navigation';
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

const { t } = createTranslator('en', { strict: true });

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

  it('runs the wizards on the Setup drafts service, with no sample field', async () => {
    const adapters = createConsoleWizardAdapters();
    expect(
      await adapters.customFields.getRequiredFields({
        objectApiName: 'PW_Shift__c',
      })
    ).toEqual([]);
    // Outside the org the app client answers from the fixtures: one sample draft.
    expect(await adapters.drafts.listDrafts()).toHaveLength(1);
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

  it('opens on Home with the tasks, no demo, and an empty drafts list', async () => {
    renderRoutes(routes, { wizardAdapters: wizardAdapters() });
    expect(
      screen.getByRole('heading', { level: 1, name: 'Home' })
    ).toBeInTheDocument();
    expect(
      await screen.findByText('You have nothing left to finish.')
    ).toBeInTheDocument();
    expect(
      screen.queryByRole('link', { name: 'New shift schedule' })
    ).not.toBeInTheDocument();
    await expectNoAxeViolations();
  });

  it('lists each task in the menu as a plain link, by section, with one blue button on the page', async () => {
    const screens: ConsoleScreenRoute[] = [
      {
        path: 'programs/new',
        element: null,
        menu: {
          section: 'shifts',
          labelKey: 'common.demo.shift.title',
          icon: 'add',
        },
      },
      {
        path: 'events/new',
        element: null,
        menu: {
          section: 'events',
          labelKey: 'common.shell.help.title',
          icon: 'calendar',
        },
      },
    ];
    renderRoutes(createConsoleRoutes(screens), {
      wizardAdapters: wizardAdapters(),
    });
    const tasks = screen.getByRole('region', { name: 'Start a task' });
    expect(
      within(tasks)
        .getAllByRole('heading', { level: 3 })
        .map(h => h.textContent)
    ).toEqual(['Shifts', 'Events']);
    const links = within(tasks).getAllByRole('link');
    expect(links.map(b => b.getAttribute('href'))).toEqual([
      '/programs/new',
      '/events/new',
    ]);
    for (const link of links) {
      expect(link).not.toHaveAttribute('data-pw-action', 'go');
      expect(link.querySelector('[data-pw-icon]')).not.toBeNull();
    }
    expect(
      screen.getByRole('main').querySelectorAll('[data-pw-action="go"]').length
    ).toBeLessThanOrEqual(1);
    await screen.findByText('You have nothing left to finish.');
    await expectNoAxeViolations();
  });

  it('says so when no task is ready yet', async () => {
    renderRoutes(createConsoleRoutes([]), { wizardAdapters: wizardAdapters() });
    expect(screen.getByText('No tasks are ready yet.')).toBeInTheDocument();
    await screen.findByText('You have nothing left to finish.');
  });

  it('lists drafts, with Finish it only where a screen runs the wizard', async () => {
    const drafts = createMemoryDraftAdapter({
      seed: [
        {
          draftId: 'd1',
          wizardId: NEW_SHIFT_SCHEDULE_ID,
          stepId: 'role',
          stepNumber: 3,
          title: 'Food Sort program',
          answers: {},
        },
        {
          draftId: 'd2',
          wizardId: 'not-built-yet',
          stepId: 'one',
          stepNumber: 1,
          title: 'Spring drive',
          answers: {},
        },
      ],
    });
    renderRoutes(routes, {
      wizardAdapters: createMockWizardAdapters({ drafts }),
    });
    expect(
      await screen.findByText('Food Sort program, saved at step 3')
    ).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'Finish it' })).toHaveAttribute(
      'href',
      '/demo/new-shift-schedule?draft=d1'
    );
    expect(
      screen.getByText('Spring drive, saved at step 1')
    ).toBeInTheDocument();
    expect(
      screen.getByText("You can't open this one here yet.")
    ).toBeInTheDocument();
  });

  it('shows a failed drafts call in plain words and tries again', async () => {
    const user = userEvent.setup();
    let fail = true;
    const drafts = {
      ...createMemoryDraftAdapter(),
      listDrafts: () =>
        fail
          ? Promise.reject(
              new PwApiError(
                'PW_Error_Not_Authorized',
                'Setup.listWizardDrafts'
              )
            )
          : Promise.resolve([]),
    };
    renderRoutes(routes, {
      wizardAdapters: createMockWizardAdapters({ drafts }),
    });
    const alert = await screen.findByRole('alert');
    expect(alert.textContent).toBe(t('shared.error.notAuthorized'));
    expect(alert.textContent).not.toMatch(/[{}<]/);
    fail = false;
    await user.click(screen.getByRole('button', { name: 'Try again' }));
    expect(
      await screen.findByText('You have nothing left to finish.')
    ).toBeInTheDocument();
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

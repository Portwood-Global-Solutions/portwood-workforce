import { cleanup, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { en } from '@/i18n/generated/catalog';
import { describe, expect, it } from 'vitest';
import { ApiProvider } from '@/api/ApiProvider';
import { createConsoleClient } from '@/api/generated';
import { createMockTransport, type MockTransportOptions } from '@/api/mocks';
import { createTranslator, type Locale } from '@/i18n';
import { expectNoAxeViolations } from '@/test/axe';
import { contactFixtures } from '@/test/fixtures';
import { renderWithProviders } from '@/test/render';
import {
  createMemoryDraftAdapter,
  createMockWizardAdapters,
  type WizardAdapters,
} from '@/wizard';
import {
  expectBlueButtonReachesPublish,
  expectKeyboardOnlyReachesPublish,
} from '@/wizard/testing';
import { LogHoursScreen } from './LogHoursScreen';
import {
  createLogHoursWizard,
  LOG_HOURS_ID,
  personField,
  type PersonChoice,
} from './logHoursWizard';
import { route } from './route';

// Friday, January 15, 2027 (FIXTURE_TODAY)
const today = () => new Date(2027, 0, 15);
const people: PersonChoice[] = contactFixtures
  .slice(0, 3)
  .map(c => ({ contactId: c.Id, name: c.Name }));
const findPeople = () => Promise.resolve(people);
const [ana, ben, dee] = people as [PersonChoice, PersonChoice, PersonChoice];

function transportFor(options: MockTransportOptions = {}) {
  return createMockTransport({
    ...options,
    handlers: {
      'Hours.getHoursTotals': ({ contactIds }) =>
        contactIds.map(contactId => ({
          contactId,
          hoursThisYear: 4,
          lifetimeHours: 12,
          shiftsCompleted: 3,
          noShows: 0,
          valueOfTime: 0,
        })),
      ...options.handlers,
    },
  });
}

function renderScreen(
  options: {
    transport?: ReturnType<typeof createMockTransport>;
    adapters?: WizardAdapters;
    find?: () => Promise<PersonChoice[]>;
    route?: string;
    locale?: Locale;
  } = {}
) {
  const transport = options.transport ?? transportFor();
  renderWithProviders(
    <ApiProvider transport={transport}>
      <LogHoursScreen findPeople={options.find ?? findPeople} today={today} />
    </ApiProvider>,
    {
      wizardAdapters: options.adapters ?? createMockWizardAdapters(),
      route: options.route,
      locale: options.locale,
    }
  );
  return transport;
}

const callsTo = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

async function goTo(stepQuestion: string) {
  await screen.findByRole('heading', { name: stepQuestion });
}

describe('Log hours (HRS-006)', () => {
  it('reaches Save with the required answers and the blue button only, then shows the totals', async () => {
    let transport = transportFor();
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = renderScreen();
      },
      answers: {
        who: { [personField(ana.contactId)]: true },
        hours: { hours: '2' },
        what: { description: 'Sorted food at the pantry' },
      },
    });
    expect(visited).toEqual(['who', 'when', 'hours', 'what', 'review']);
    expect(callsTo(transport, 'Hours.logHours')[0]?.input).toEqual({
      request: {
        contactIds: [ana.contactId],
        entries: [
          {
            programId: null,
            placementId: null,
            entryDate: '2027-01-15',
            hours: 2,
            description: 'Sorted food at the pantry',
          },
        ],
      },
    });
    expect(callsTo(transport, 'Hours.getHoursTotals')[0]?.input).toEqual({
      contactIds: [ana.contactId],
    });
    expect(
      screen.getByText(
        `Hours saved for 1 person. Totals now: ${ana.name}, 12 hours in all`
      )
    ).toBeInTheDocument();
  });

  it('logs two hours for three people for yesterday in one call', async () => {
    let transport = transportFor();
    await expectBlueButtonReachesPublish({
      render: () => {
        transport = renderScreen();
      },
      answers: {
        who: {
          [personField(ana.contactId)]: true,
          [personField(ben.contactId)]: true,
          [personField(dee.contactId)]: true,
        },
        when: { workDate: '2027-01-14' },
        hours: { hours: '2' },
        what: { description: 'Phone calls' },
      },
    });
    const [call] = callsTo(transport, 'Hours.logHours');
    expect(call?.input).toMatchObject({
      request: {
        contactIds: [ana.contactId, ben.contactId, dee.contactId],
        entries: [{ entryDate: '2027-01-14', hours: 2 }],
      },
    });
    expect(screen.getByText(/Hours saved for 3 people/)).toBeInTheDocument();
    expect(screen.getByText(new RegExp(dee.name))).toBeInTheDocument();
  });

  it('works with the keyboard alone and has no axe violations', async () => {
    await expectKeyboardOnlyReachesPublish({
      render: () => {
        renderScreen();
      },
      answers: {
        who: { [personField(ben.contactId)]: true },
        hours: { hours: '1.5' },
        what: { description: 'Fixed the shed' },
      },
    });
    await expectNoAxeViolations(document.body);
  });

  it('asks for at least one person', async () => {
    const user = userEvent.setup();
    renderScreen();
    await goTo('Who are the hours for?');
    await user.click(screen.getByRole('button', { name: 'Next' }));
    expect(
      await screen.findAllByText('Pick at least one person.')
    ).not.toHaveLength(0);
  });

  it('refuses hours in the future on the date step', async () => {
    const user = userEvent.setup();
    const transport = renderScreen();
    await goTo('Who are the hours for?');
    await user.click(screen.getByLabelText(ana.name));
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await goTo('What day was the work?');
    const date = screen.getByLabelText('Day of the work');
    await user.clear(date);
    await user.type(date, '2027-01-16');
    await user.click(screen.getByRole('button', { name: 'Next' }));
    expect(
      await screen.findAllByText(
        'That day has not come yet. Pick today or a day before.'
      )
    ).not.toHaveLength(0);
    expect(callsTo(transport, 'Hours.logHours')).toHaveLength(0);
  });

  it('shows the PW_Error_Hrs_Hours_Too_High message for more hours than a day holds', async () => {
    const user = userEvent.setup();
    renderScreen();
    await goTo('Who are the hours for?');
    await user.click(screen.getByLabelText(ana.name));
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await goTo('What day was the work?');
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await goTo('How many hours did each person give?');
    await user.type(screen.getByLabelText('Hours for each person'), '25');
    await user.click(screen.getByRole('button', { name: 'Next' }));
    expect(
      await screen.findAllByText('That is more hours than fit in one day.')
    ).not.toHaveLength(0);
  });

  it('refuses more than 200 people with the PW_Error_Too_Many message', () => {
    const i18n = createTranslator('en', { strict: true });
    const many = Array.from({ length: 201 }, (_, index) => ({
      contactId: `${ana.contactId.slice(0, 12)}${String(index).padStart(6, '0')}`,
      name: `${ana.name} ${index}`,
    }));
    const definition = createLogHoursWizard({
      client: createConsoleClient(transportFor()),
      people: many,
      i18n,
      today,
    });
    const answers = Object.fromEntries(
      many.map(p => [personField(p.contactId), true])
    );
    expect(definition.steps[0]!.validate!(answers, i18n)).toEqual([
      { key: 'shared.error.tooMany' },
    ]);
  });

  it('sends 200 people in one logHours call', async () => {
    const i18n = createTranslator('en', { strict: true });
    const transport = transportFor();
    const many = Array.from({ length: 200 }, (_, index) => ({
      contactId: `${ana.contactId.slice(0, 12)}${String(index).padStart(6, '0')}`,
      name: `${ana.name} ${index}`,
    }));
    const definition = createLogHoursWizard({
      client: createConsoleClient(transport),
      people: many,
      i18n,
      today,
    });
    const answers = {
      ...Object.fromEntries(many.map(p => [personField(p.contactId), true])),
      workDate: '2027-01-14',
      hours: '2',
      description: 'Team day',
    };
    expect(definition.steps[0]!.validate!(answers, i18n)).toEqual([]);
    const result = await definition.publish(answers, {});
    expect(callsTo(transport, 'Hours.logHours')).toHaveLength(1);
    expect(
      (
        callsTo(transport, 'Hours.logHours')[0]?.input as {
          request: { contactIds: string[] };
        }
      ).request.contactIds
    ).toHaveLength(200);
    expect(result.message).toMatchObject({
      pluralKey: 'hours.log.done',
      count: 200,
    });
  });

  async function publishOnePerson(labelKey: string) {
    const transport = transportFor({
      failures: { 'Hours.logHours': labelKey },
    });
    const user = userEvent.setup();
    renderScreen({ transport });
    await goTo('Who are the hours for?');
    await user.click(screen.getByLabelText(ana.name));
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await goTo('What day was the work?');
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await goTo('How many hours did each person give?');
    await user.type(screen.getByLabelText('Hours for each person'), '2');
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await goTo('What did they do?');
    await user.type(screen.getByLabelText('What they did'), 'Sorting');
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await user.click(await screen.findByRole('button', { name: 'Publish' }));
    return transport;
  }

  it('keeps the answers and says nothing was saved when logHours fails in a way no one named', async () => {
    const transport = await publishOnePerson('PW_Error_Unexpected');
    expect(
      await screen.findByText(/We could not publish this, so nothing went live/)
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Hours.getHoursTotals')).toHaveLength(0);
    expect(document.querySelector('[data-pw-wizard-done]')).toBeNull();
  });

  it.each([
    ['PW_Error_Hrs_Hours_Too_High', 'hours', 'hours.error.hoursTooHigh'],
    ['PW_Error_Too_Many', 'who', 'shared.error.tooMany'],
    ['PW_Error_Validation', 'review', 'shared.error.validation'],
  ] as const)(
    'shows %s in plain words on the step that fixes it (%s)',
    async (labelKey, stepId, messageKey) => {
      const transport = await publishOnePerson(labelKey);
      const step = await waitFor(() => {
        const form = document.querySelector<HTMLFormElement>(
          `form[data-pw-wizard-step="${stepId}"][data-pw-state="ready"]`
        );
        if (!form || !form.textContent?.includes(en[messageKey]))
          throw new Error(`not showing ${messageKey} on ${stepId} yet`);
        return form;
      });
      expect(step.textContent).not.toMatch(/PW_Error|[{}]/);
      expect(screen.queryByText(/We could not publish this/)).toBeNull();
      expect(callsTo(transport, 'Hours.getHoursTotals')).toHaveLength(0);
    }
  );

  it('still reports the save when the totals cannot be read', async () => {
    const i18n = createTranslator('en', { strict: true });
    const transport = transportFor({
      failures: { 'Hours.getHoursTotals': 'PW_Error_Too_Many' },
    });
    const definition = createLogHoursWizard({
      client: createConsoleClient(transport),
      people,
      i18n,
      today,
    });
    const result = await definition.publish(
      { [personField(ana.contactId)]: true, hours: '1', description: 'Help' },
      {}
    );
    expect(result.message).toEqual({ pluralKey: 'hours.log.saved', count: 1 });
    expect(i18n.message(result.message)).toBe('Hours saved for 1 person.');
  });

  it('Stop saves a draft, and reopening the wizard resumes it; Back is a plain link', async () => {
    const drafts = createMemoryDraftAdapter();
    const adapters = createMockWizardAdapters({ drafts });
    const user = userEvent.setup();
    const first = renderScreen({ adapters });
    await goTo('Who are the hours for?');
    await user.click(screen.getByLabelText(ana.name));
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await goTo('What day was the work?');
    const back = document.querySelector('[data-pw-action="back"]');
    expect(back?.className).toContain('pw-link-button');
    await user.click(screen.getByRole('button', { name: /Stop/ }));
    const [draft] = await waitFor(async () => {
      const found = await drafts.listDrafts();
      expect(found).toHaveLength(1);
      return found;
    });
    expect(draft).toMatchObject({ wizardId: LOG_HOURS_ID, stepId: 'when' });
    expect(callsTo(first, 'Hours.logHours')).toHaveLength(0);

    cleanup();
    renderScreen({ adapters, route: `/hours/new?draft=${draft!.draftId}` });
    await goTo('What day was the work?');
    await user.click(
      document.querySelector<HTMLElement>('[data-pw-action="back"]')!
    );
    await goTo('Who are the hours for?');
    expect(screen.getByLabelText(ana.name)).toBeChecked();
  });

  it('says so in plain words when no list of people is there yet', async () => {
    renderWithProviders(
      <ApiProvider transport={transportFor()}>
        <LogHoursScreen />
      </ApiProvider>
    );
    const alert = await screen.findByRole('alert');
    expect(alert.textContent).not.toMatch(/PW_Error|[{}]/);
    expect(screen.queryByRole('button', { name: 'Next' })).toBeNull();
  });

  it('takes every word from the message catalog, in Spanish too', async () => {
    renderScreen({ locale: 'es' });
    expect(
      await screen.findByRole('heading', { name: '¿Para quién son las horas?' })
    ).toBeInTheDocument();
  });

  it('brings its own route, which resumes its drafts', () => {
    expect(route.path).toBe('hours/new');
    expect(route.wizardIds).toEqual([LOG_HOURS_ID]);
    expect(route.menu).toMatchObject({
      section: 'hours',
      labelKey: 'hours.log.title',
    });
  });
  it('reads the answers back on review and names the draft after the people', () => {
    const i18n = createTranslator('en', { strict: true });
    const definition = createLogHoursWizard({
      client: createConsoleClient(transportFor()),
      people,
      i18n,
    });
    const answers = {
      [personField(ana.contactId)]: true,
      [personField(ben.contactId)]: true,
    };
    const sentences = definition.review
      .sentences(answers, i18n)
      .map(s => i18n.message(s));
    expect(sentences[0]).toBe(`For 2 people: ${ana.name} and ${ben.name}`);
    expect(sentences[1]).toMatch(/^0 hours each on /);
    expect(sentences[2]).toBe('Work: ');
    expect(definition.draftTitle?.(answers, i18n)).toBe(
      `${ana.name} and ${ben.name}`
    );
    expect(definition.whatsNext?.({ message: { text: '' } }, answers)).toEqual([
      expect.objectContaining({ to: '/hours/approve' }),
    ]);
  });

  it('names a person the totals list by Id when they were not offered', async () => {
    const i18n = createTranslator('en', { strict: true });
    const transport = transportFor({
      handlers: {
        'Hours.getHoursTotals': () => [
          {
            contactId: dee.contactId,
            hoursThisYear: 1,
            lifetimeHours: 5,
            shiftsCompleted: 1,
            noShows: 0,
            valueOfTime: 0,
          },
        ],
      },
    });
    const definition = createLogHoursWizard({
      client: createConsoleClient(transport),
      people: [ana],
      i18n,
      today,
    });
    const result = await definition.publish(
      { [personField(ana.contactId)]: true },
      {}
    );
    expect(i18n.message(result.message)).toContain(
      `${dee.contactId}, 5 hours in all`
    );
    expect(callsTo(transport, 'Hours.logHours')[0]?.input).toMatchObject({
      request: { entries: [{ entryDate: '2027-01-15', description: '' }] },
    });
  });
});

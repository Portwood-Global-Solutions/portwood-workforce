import { screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  type ProgramView,
  type WaiverTemplateView,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { en } from '@/i18n/generated/catalog';
import { renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import { createMockWizardAdapters } from '@/wizard';
import {
  expectBlueButtonReachesPublish,
  expectKeyboardOnlyReachesPublish,
} from '@/wizard/testing';
import { WaiverWizardScreen } from './WaiverWizardScreen';
import {
  WaiversScreen,
  WAIVERS_PAGE_SIZE,
  sortVersions,
} from './WaiversScreen';
import {
  answersFrom,
  htmlToText,
  textToHtml,
  toWaiverDraft,
} from './waiverWizard';

const GARDEN_ID = 'a0PPW0000000000001';
const KITCHEN_ID = 'a0PPW0000000000002';
const SAVED_ID = 'a0WPW0000000000009';

function program(overrides: Partial<ProgramView>): ProgramView {
  return sample('ProgramView', {
    status: 'Active',
    ...overrides,
  }) as ProgramView;
}

function version(
  overrides: Partial<WaiverTemplateView> = {}
): WaiverTemplateView {
  return sample('WaiverTemplateView', {
    name: 'Garden safety',
    version: 1,
    status: 'Active',
    bodyHtml: '<p>Wear gloves.</p>',
    validityMonths: 12,
    guardianForMinors: true,
    acceptedCount: 4,
    ...overrides,
  }) as WaiverTemplateView;
}

const PROGRAMS = [
  program({ programId: GARDEN_ID, name: 'Garden Days' }),
  program({ programId: KITCHEN_ID, name: 'Kitchen' }),
  program({
    programId: 'a0PPW0000000000003',
    name: 'Old Drive',
    status: 'Closed',
  }),
];

function setup(options: MockTransportOptions = {}, route = '/waivers/new') {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'ShiftGeneration.listPrograms': () => PROGRAMS,
      'Waiver.listTemplates': () => [
        version({ templateId: 'a0WPW0000000000001' }),
      ],
      'Waiver.saveTemplateDraft': ({ draft }) =>
        version({
          templateId: SAVED_ID,
          name: draft.name,
          status: 'Draft',
          version: 1,
        }),
      'Waiver.activateTemplate': ({ templateId }) =>
        version({ templateId, name: 'Kitchen rules', version: 1 }),
      ...options.handlers,
    },
  });
  const client = createConsoleClient(transport);
  const view = renderWithProviders(<WaiverWizardScreen client={client} />, {
    wizardAdapters: createMockWizardAdapters(),
    route,
  });
  return { transport, view };
}

const calls = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

const ANSWERS = {
  name: { name: 'Kitchen rules' },
  text: { text: 'Wash your hands.' },
  programs: { [`program-${KITCHEN_ID}`]: true },
};

describe('New waiver wizard (WVR-003)', () => {
  it('passes the blue-button test and activates through saveTemplateDraft and activateTemplate', async () => {
    let transport!: ReturnType<typeof createMockTransport>;
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = setup().transport;
      },
      answers: ANSWERS,
    });
    expect(visited).toEqual([
      'name',
      'text',
      'programs',
      'often',
      'guardian',
      'review',
    ]);
    expect(calls(transport, 'Waiver.saveTemplateDraft')[0]?.input).toEqual({
      draft: {
        name: 'Kitchen rules',
        bodyHtml: '<p>Wash your hands.</p>',
        validityMonths: 12,
        guardianForMinors: true,
        programIds: [KITCHEN_ID],
        roleIds: [],
      },
    });
    expect(calls(transport, 'Waiver.activateTemplate')[0]?.input).toEqual({
      templateId: SAVED_ID,
    });
    expect(
      screen.getByText(
        'Kitchen rules version 1 is in use. People will sign it next time.'
      )
    ).toBeInTheDocument();
  });

  it('passes the keyboard-only test', async () => {
    const { visited } = await expectKeyboardOnlyReachesPublish({
      render: () => setup(),
      answers: ANSWERS,
    });
    expect(visited.at(-1)).toBe('review');
  });

  it('lists only open programs, and asks for one before going on', async () => {
    const user = userEvent.setup();
    setup();
    await user.type(
      await screen.findByRole('textbox', { name: 'Waiver name' }),
      'Kitchen rules'
    );
    await user.click(screen.getByRole('button', { name: /Next/ }));
    await user.type(
      await screen.findByRole('textbox', { name: 'Waiver text' }),
      'Wash your hands.'
    );
    await user.click(screen.getByRole('button', { name: /Next/ }));
    expect(
      await screen.findByRole('checkbox', { name: 'Kitchen' })
    ).toBeInTheDocument();
    expect(
      screen.queryByRole('checkbox', { name: 'Old Drive' })
    ).not.toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /Next/ }));
    expect(
      await screen.findByText('Pick at least one program.')
    ).toBeInTheDocument();
  });

  it('catches a name another waiver has and blank text on their steps', async () => {
    const user = userEvent.setup();
    setup();
    await user.type(
      await screen.findByRole('textbox', { name: 'Waiver name' }),
      'garden SAFETY'
    );
    await user.click(screen.getByRole('button', { name: /Next/ }));
    expect(
      await screen.findByText('Another waiver has this name. Pick a new one.')
    ).toBeInTheDocument();
    await user.clear(screen.getByRole('textbox', { name: 'Waiver name' }));
    await user.type(
      screen.getByRole('textbox', { name: 'Waiver name' }),
      'Kitchen rules'
    );
    await user.click(screen.getByRole('button', { name: /Next/ }));
    await user.type(
      await screen.findByRole('textbox', { name: 'Waiver text' }),
      '   '
    );
    await user.click(screen.getByRole('button', { name: /Next/ }));
    expect(
      await screen.findByRole('textbox', { name: 'Waiver text' })
    ).toBeInTheDocument();
  });

  async function toReview(user: ReturnType<typeof userEvent.setup>) {
    await user.type(
      await screen.findByRole('textbox', { name: 'Waiver name' }),
      'Kitchen rules'
    );
    await user.click(screen.getByRole('button', { name: /Next/ }));
    await user.type(
      await screen.findByRole('textbox', { name: 'Waiver text' }),
      'Wash your hands.{Enter}{Enter}Tie back long hair.'
    );
    await user.click(screen.getByRole('button', { name: /Next/ }));
    await user.click(await screen.findByRole('checkbox', { name: 'Kitchen' }));
    for (const next of [
      /How often do/,
      /Does a parent sign/,
      /Everyone in Kitchen/,
    ]) {
      await user.click(screen.getByRole('button', { name: /Next/ }));
      await screen.findAllByText(next);
    }
  }

  it('shows the text as people will read it on the review step', async () => {
    const user = userEvent.setup();
    setup();
    await toReview(user);
    const preview = await screen.findByRole('region', {
      name: 'What people will read',
    });
    expect(
      within(preview).getByText('Tie back long hair.')
    ).toBeInTheDocument();
    expect(
      screen.getByText('Everyone in Kitchen signs it.')
    ).toBeInTheDocument();
    expect(screen.getByText('People sign it every year.')).toBeInTheDocument();
    await expectNoAxeViolations(document.body);
  });

  it('puts an empty-text refusal back on the text step in plain words', async () => {
    const user = userEvent.setup();
    setup({
      failures: { 'Waiver.saveTemplateDraft': 'PW_Error_Wvr_Empty_Body' },
    });
    await toReview(user);
    await user.click(screen.getByRole('button', { name: /Publish|Activate/ }));
    expect(
      await screen.findByRole('textbox', { name: 'Waiver text' })
    ).toBeInTheDocument();
    expect(screen.getByText(en['waiver.error.emptyBody'])).toBeInTheDocument();
  });

  it('starts a new version from a live one with its answers filled in', async () => {
    const live = version({
      templateId: 'a0WPW0000000000001',
      bodyHtml: '<p>Wear gloves.</p><p>Drink water.</p>',
      validityMonths: null,
      guardianForMinors: false,
    });
    expect(answersFrom(live)).toEqual({
      templateId: 'a0WPW0000000000001',
      name: 'Garden safety',
      text: 'Wear gloves.\n\nDrink water.',
      often: 'once',
      guardian: 'no',
    });
    setup({}, '/waivers/new?template=a0WPW0000000000001');
    expect(
      await screen.findByRole('textbox', { name: 'Waiver name' })
    ).toHaveValue('Garden safety');
  });
});

describe('waiver text', () => {
  it('turns typed text into safe paragraphs and back', () => {
    const html = textToHtml('Line <one>\nline two\n\nPart & two');
    expect(html).toBe(
      '<p>Line &lt;one&gt;<br>line two</p><p>Part &amp; two</p>'
    );
    expect(htmlToText(html)).toBe('Line <one>\nline two\n\nPart & two');
  });

  it('makes a once-only waiver with no months', () => {
    expect(
      toWaiverDraft({
        name: ' A ',
        text: 'B',
        often: 'once',
        guardian: 'no',
        programs: 'x,y',
      })
    ).toEqual({
      templateId: undefined,
      name: 'A',
      bodyHtml: '<p>B</p>',
      validityMonths: null,
      guardianForMinors: false,
      programIds: ['x', 'y'],
      roleIds: [],
    });
  });
});

describe('Waivers list (WVR-003)', () => {
  function list(rows: WaiverTemplateView[]) {
    const transport = createMockTransport({
      handlers: { 'Waiver.listTemplates': () => rows },
    });
    renderWithProviders(
      <WaiversScreen client={createConsoleClient(transport)} />,
      {
        route: '/waivers',
      }
    );
  }

  it('shows 200 versions 25 a page, sorted by name then newest first', async () => {
    const user = userEvent.setup();
    const rows = Array.from({ length: 200 }, (_, i) =>
      version({
        templateId: `a0WPW${String(i).padStart(13, '0')}`,
        name: `Waiver ${String(Math.floor(i / 2)).padStart(3, '0')}`,
        version: (i % 2) + 1,
        status: i % 2 ? 'Active' : 'Retired',
      })
    );
    list(rows);
    const table = await screen.findByRole('table');
    expect(within(table).getAllByRole('row')).toHaveLength(
      WAIVERS_PAGE_SIZE + 1
    );
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    expect(sortVersions(rows)[0]?.version).toBe(2);
    await user.click(screen.getByRole('button', { name: /Next/ }));
    expect(screen.getByText('Page 2 of 8')).toBeInTheDocument();
    expect(
      screen.getAllByRole('link', { name: /New version of Waiver 013/ })[0]
    ).toHaveAttribute(
      'href',
      expect.stringContaining('/waivers/new?template=')
    );
  });

  it('has one blue button and an empty state that starts the wizard', async () => {
    list([]);
    expect(
      await screen.findByText('You have no waivers yet.')
    ).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: /Write your first waiver/ })
    ).toHaveAttribute('href', '/waivers/new');
    expect(document.querySelectorAll('[data-pw-action="go"]')).toHaveLength(1);
    await expectNoAxeViolations(document.body);
  });
});

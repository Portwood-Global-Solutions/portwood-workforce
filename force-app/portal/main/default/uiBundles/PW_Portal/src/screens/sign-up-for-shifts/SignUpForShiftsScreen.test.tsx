import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import axe from 'axe-core';
import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  createFetchTransport,
  createPortalClient,
  type EligibilityReason,
  type OpenShiftView,
  type PortalClient,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { I18nProvider, type Locale } from '@/i18n';
import { en } from '@/i18n/generated/catalog';
import {
  SignUpForShiftsScreen,
  type GroupMember,
} from './SignUpForShiftsScreen';
import {
  formatShiftTime,
  safeActionUrl,
  shiftDay,
  shiftHours,
} from './shiftList';

const SHIFT = sample('OpenShiftView', {
  shiftId: 'a0PPW0000000000001',
  roleName: 'Saturday Food Sort',
  locationName: 'North Pantry',
  spotsLeft: 3,
});

function shifts(count: number): OpenShiftView[] {
  return Array.from({ length: count }, (_, index) =>
    sample('OpenShiftView', {
      shiftId: `a0PPW${String(index).padStart(13, '0')}`,
      roleName: `Shift ${index + 1}`,
      startsAt: new Date(Date.UTC(2027, 0, 1 + index, 15)).toISOString(),
      endsAt: new Date(Date.UTC(2027, 0, 1 + index, 18)).toISOString(),
    })
  );
}

function reason(overrides: Partial<EligibilityReason>): EligibilityReason {
  return sample('EligibilityReason', {
    blocking: true,
    messageKey: 'not-a-label',
    actionKey: null,
    actionUrl: null,
    ...overrides,
  });
}

interface Setup {
  options?: MockTransportOptions;
  client?: PortalClient;
  signedIn?: boolean;
  members?: GroupMember[];
  locale?: Locale;
}

function setup({
  options = {},
  client,
  signedIn = true,
  members,
  locale = 'en',
}: Setup = {}) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'ShiftGeneration.listOpenShifts': () => Promise.resolve([SHIFT]),
      'Eligibility.checkMyEligibility': () =>
        Promise.resolve([
          sample('EligibilityResult', {
            shiftId: SHIFT.shiftId,
            eligible: true,
            reasons: [],
          }),
        ]),
      'Assignment.claimShift': () =>
        Promise.resolve(
          sample('AssignmentResult', {
            shiftId: SHIFT.shiftId,
            status: 'Confirmed',
            reasons: [],
          })
        ),
      ...options.handlers,
    },
  });
  const onSignIn = vi.fn();
  const onSessionExpired = vi.fn();
  const user = userEvent.setup();
  const view = render(
    <I18nProvider locale={locale} strict>
      <SignUpForShiftsScreen
        client={client ?? createPortalClient(transport)}
        signedIn={signedIn}
        onSignIn={onSignIn}
        onSessionExpired={onSessionExpired}
        members={members}
      />
    </I18nProvider>
  );
  return { transport, onSignIn, onSessionExpired, user, view };
}

async function openShift(user: ReturnType<typeof userEvent.setup>) {
  await user.click(await screen.findByRole('button', { name: SHIFT.roleName }));
}

async function expectNoAxeViolations(container: Element) {
  const results = await axe.run(container, {
    rules: { 'color-contrast': { enabled: false }, region: { enabled: false } },
  });
  expect(results.violations.map(violation => violation.id)).toEqual([]);
}

afterEach(() => {
  vi.restoreAllMocks();
});

describe('SignUpForShiftsScreen', () => {
  it('renders from the generated fixtures on the mock transport', async () => {
    const transport = createMockTransport();
    render(
      <I18nProvider locale="en" strict>
        <SignUpForShiftsScreen
          client={createPortalClient(transport)}
          signedIn
          onSignIn={vi.fn()}
          onSessionExpired={vi.fn()}
        />
      </I18nProvider>
    );
    expect(
      await screen.findByRole('button', { name: 'Sample role name' })
    ).toBeInTheDocument();
    expect(screen.getByText('Sample location name')).toBeInTheDocument();
    expect(screen.getByText('3 spots left')).toBeInTheDocument();
  });

  it('calls ShiftGeneration.listOpenShifts through the generated client and shows its answer', async () => {
    const { transport } = setup();
    expect(
      await screen.findByRole('button', { name: SHIFT.roleName })
    ).toBeInTheDocument();
    expect(transport.calls[0]).toEqual({
      key: 'ShiftGeneration.listOpenShifts',
      input: { query: { range: null, programIds: [], chapterIds: [] } },
    });
    // The short day, then the hours on a second, muted line (standard, section 7).
    // Intl puts thin spaces in the range, so match the cell text exactly.
    const exactly = (text: string) => (_: string, node: Element | null) =>
      node?.textContent === text && node.children.length === 0;
    expect(
      screen.getByText(exactly(shiftDay(SHIFT.startsAt, 'en')))
    ).toBeInTheDocument();
    expect(
      screen.getByText(exactly(shiftHours(SHIFT.startsAt, SHIFT.endsAt, 'en')))
    ).toHaveClass('pw-signup__meta');
    expect(screen.getByText('Open shifts (1)')).toBeInTheDocument();
  });

  it('shows the empty message with a button that looks again', async () => {
    let open: OpenShiftView[] = [];
    const { transport, user } = setup({
      options: {
        handlers: {
          'ShiftGeneration.listOpenShifts': () => Promise.resolve(open),
        },
      },
    });
    expect(
      await screen.findByText(en['signUp.list.empty'])
    ).toBeInTheDocument();
    open = [SHIFT];
    await user.click(
      screen.getByRole('button', { name: en['signUp.list.emptyAction'] })
    );
    expect(
      await screen.findByRole('button', { name: SHIFT.roleName })
    ).toBeInTheDocument();
    expect(
      transport.calls.filter(
        call => call.key === 'ShiftGeneration.listOpenShifts'
      )
    ).toHaveLength(2);
  });

  it('follows the design standard: page header, How it works, one blue button per view', async () => {
    const { user, view } = setup();
    await screen.findByRole('button', { name: SHIFT.roleName });
    const blue = () => view.container.querySelectorAll('[data-pw-action="go"]');
    expect(view.container.querySelectorAll('h1')).toHaveLength(1);
    expect(screen.getByText(en['signUp.eyebrow'])).toBeInTheDocument();
    expect(screen.getByText(en['signUp.intro'])).toBeInTheDocument();
    expect(
      screen.getByRole('heading', { name: en['signUp.guide.title'] })
    ).toBeInTheDocument();
    expect(blue()).toHaveLength(0);
    await openShift(user);
    await screen.findByRole('button', { name: 'Sign up' });
    expect(view.container.querySelectorAll('h1')).toHaveLength(1);
    expect(screen.getByText(en['signUp.details.intro'])).toBeInTheDocument();
    expect(blue()).toHaveLength(1);
  });

  it('A volunteer signs up for an open shift (Eligibility.checkMyEligibility, Assignment.claimShift)', async () => {
    const { transport, user } = setup();
    await openShift(user);
    const signUp = await screen.findByRole('button', { name: 'Sign up' });
    expect(transport.calls.map(call => call.key)).toContain(
      'Eligibility.checkMyEligibility'
    );
    expect(
      transport.calls.find(
        call => call.key === 'Eligibility.checkMyEligibility'
      )?.input
    ).toEqual({
      shiftIds: [SHIFT.shiftId],
    });
    await waitFor(() =>
      expect(document.activeElement).toHaveTextContent(SHIFT.roleName)
    );
    expect(document.activeElement?.tagName).toBe('H1');
    await user.click(signUp);
    const title = await screen.findByText(en['signUp.done.title']);
    const notice = title.closest('.pw-notice');
    expect(notice).not.toBeNull();
    const box = within(notice as HTMLElement);
    expect(notice?.textContent).toContain(
      formatShiftTime(SHIFT.startsAt, SHIFT.endsAt, 'en')
    );
    expect(box.getByText('North Pantry')).toBeInTheDocument();
    expect(box.getByText(en['signUp.done.email'])).toBeInTheDocument();
    expect(
      transport.calls.find(call => call.key === 'Assignment.claimShift')?.input
    ).toEqual({
      shiftId: SHIFT.shiftId,
    });
    expect(screen.queryByRole('button', { name: 'Sign up' })).toBeNull();
  });

  it('A full shift offers the waitlist and shows the place (Waitlist.getMyWaitlistPlace)', async () => {
    const { transport, user } = setup({
      options: {
        handlers: {
          'Eligibility.checkMyEligibility': () =>
            Promise.resolve([
              sample('EligibilityResult', {
                shiftId: SHIFT.shiftId,
                // Live contract: CapacityFull never blocks; the person may join the line.
                eligible: true,
                reasons: [reason({ code: 'CapacityFull', blocking: false })],
              }),
            ]),
          'Assignment.claimShift': () =>
            Promise.resolve(
              sample('AssignmentResult', {
                shiftId: SHIFT.shiftId,
                status: 'Waitlisted',
                waitlistPosition: 2,
                reasons: [],
              })
            ),
          'Waitlist.getMyWaitlistPlace': () =>
            Promise.resolve(
              sample('MyWaitlistPlace', {
                shiftId: SHIFT.shiftId,
                position: 2,
                aheadOfYou: 1,
              })
            ),
        },
      },
    });
    await openShift(user);
    expect(
      await screen.findByText(en['signUp.details.full'])
    ).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Sign up' })).toBeNull();
    await user.click(screen.getByRole('button', { name: 'Join the waitlist' }));
    expect(
      await screen.findByText('You are number 2 in line.')
    ).toBeInTheDocument();
    expect(screen.getByText('1 person is ahead of you.')).toBeInTheDocument();
    expect(
      transport.calls.find(call => call.key === 'Waitlist.getMyWaitlistPlace')
        ?.input
    ).toEqual({
      shiftId: SHIFT.shiftId,
    });
  });

  it('shows an Open-Ended shift (no spots count) as No limit and never full', async () => {
    const dropIn = { ...SHIFT, spotsLeft: null };
    const { transport, user } = setup({
      options: {
        handlers: {
          'ShiftGeneration.listOpenShifts': () => Promise.resolve([dropIn]),
        },
      },
    });
    expect(
      await screen.findByText(en['signUp.spots.noLimit'])
    ).toBeInTheDocument();
    await openShift(user);
    const signUp = await screen.findByRole('button', { name: 'Sign up' });
    expect(screen.getByText(en['signUp.spots.noLimit'])).toBeInTheDocument();
    expect(screen.queryByText(en['signUp.details.full'])).toBeNull();
    expect(
      screen.queryByRole('button', { name: 'Join the waitlist' })
    ).toBeNull();
    await user.click(signUp);
    expect(
      await screen.findByText(en['signUp.done.title'])
    ).toBeInTheDocument();
    expect(
      transport.calls.find(call => call.key === 'Assignment.claimShift')?.input
    ).toEqual({ shiftId: SHIFT.shiftId });
  });

  it('falls back to the waitlist position from the claim when the place cannot be read', async () => {
    const { user } = setup({
      options: {
        failures: {
          'Waitlist.getMyWaitlistPlace': 'PW_Error_Wtl_Not_Waitlisted',
        },
        handlers: {
          'Assignment.claimShift': () =>
            Promise.resolve(
              sample('AssignmentResult', {
                status: 'Waitlisted',
                waitlistPosition: 4,
                reasons: [],
              })
            ),
        },
      },
    });
    await openShift(user);
    await user.click(await screen.findByRole('button', { name: 'Sign up' }));
    expect(
      await screen.findByText('You are number 4 in line.')
    ).toBeInTheDocument();
  });

  it('A missing waiver is shown with a link to sign it, and no Sign up button', async () => {
    const { transport, user } = setup({
      options: {
        handlers: {
          'Eligibility.checkMyEligibility': () =>
            Promise.resolve([
              sample('EligibilityResult', {
                shiftId: SHIFT.shiftId,
                eligible: false,
                reasons: [
                  reason({
                    code: 'MissingWaiver',
                    actionUrl: '#/waivers/sign',
                  }),
                ],
              }),
            ]),
        },
      },
    });
    await openShift(user);
    expect(
      await screen.findByText(en['signUp.details.blocked'])
    ).toBeInTheDocument();
    expect(
      screen.getByText(en['signUp.reason.missingWaiver'])
    ).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: 'Sign the waiver' })
    ).toHaveAttribute('href', '#/waivers/sign');
    expect(screen.queryByRole('button', { name: 'Sign up' })).toBeNull();
    expect(
      screen.queryByRole('button', { name: 'Join the waitlist' })
    ).toBeNull();
    expect(transport.calls.map(call => call.key)).not.toContain(
      'Assignment.claimShift'
    );
  });

  it('uses the service label for a reason when the catalog has it', async () => {
    const { user } = setup({
      options: {
        handlers: {
          'Eligibility.checkMyEligibility': () =>
            Promise.resolve([
              sample('EligibilityResult', {
                shiftId: SHIFT.shiftId,
                eligible: false,
                reasons: [
                  reason({
                    code: 'CustomRule',
                    messageKey: 'PW_Error_Elg_Rule_Failed',
                    actionKey: 'PW_Error_Asg_Overlap',
                    actionUrl: '/volunteer/rules',
                  }),
                ],
              }),
            ]),
        },
      },
    });
    await openShift(user);
    expect(
      await screen.findByText(en['eligibility.error.ruleFailed'], {
        exact: false,
      })
    ).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: en['assignment.error.overlap'] })
    ).toHaveAttribute('href', '/volunteer/rules');
  });

  it('never links a reason to another site or a script', () => {
    expect(safeActionUrl('javascript:alert(1)')).toBeNull();
    expect(safeActionUrl('//evil.example/x')).toBeNull();
    expect(safeActionUrl('https://evil.example/x')).toBeNull();
    expect(safeActionUrl('/\\evil.example')).toBeNull();
    expect(safeActionUrl('#/ok to go')).toBeNull();
    expect(safeActionUrl(null)).toBeNull();
    expect(safeActionUrl('#/waivers')).toBe('#/waivers');
    expect(safeActionUrl('/volunteer/x')).toBe('/volunteer/x');
  });

  it('shows a request that waits for a coordinator', async () => {
    const { user } = setup({
      options: {
        handlers: {
          'Assignment.claimShift': () =>
            Promise.resolve(
              sample('AssignmentResult', {
                status: 'Requested',
                reasons: [reason({ code: 'Overlap', blocking: false })],
              })
            ),
        },
      },
    });
    await openShift(user);
    await user.click(await screen.findByRole('button', { name: 'Sign up' }));
    expect(await screen.findByText(en['signUp.requested'])).toBeInTheDocument();
    expect(screen.getByText(en['signUp.reason.overlap'])).toBeInTheDocument();
  });

  it.each([
    ['PW_Error_Asg_Overlap', 'assignment.error.overlap'],
    ['PW_Error_Asg_Not_Eligible', 'assignment.error.notEligible'],
    ['PW_Error_Not_Found', 'shared.error.notFound'],
    ['PW_Error_Validation', 'shared.error.validation'],
  ] as const)(
    'shows the %s message in plain words on the step',
    async (label, key) => {
      const { user, onSessionExpired } = setup({
        options: { failures: { 'Assignment.claimShift': label } },
      });
      await openShift(user);
      await user.click(await screen.findByRole('button', { name: 'Sign up' }));
      expect(await screen.findByRole('alert')).toHaveTextContent(en[key]);
      expect(
        screen.getByRole('button', { name: 'Sign up' })
      ).toBeInTheDocument();
      expect(onSessionExpired).not.toHaveBeenCalled();
    }
  );

  it('shows the PW_Error_Not_Authorized message, clears the session, and shows Sign in', async () => {
    const { user, onSessionExpired, onSignIn } = setup({
      options: {
        failures: { 'Assignment.claimShift': 'PW_Error_Not_Authorized' },
      },
    });
    await openShift(user);
    await user.click(await screen.findByRole('button', { name: 'Sign up' }));
    expect(onSessionExpired).toHaveBeenCalledTimes(1);
    const signIn = await screen.findByRole('button', { name: 'Sign in' });
    expect(screen.getByText(en['signUp.signIn.needed'])).toBeInTheDocument();
    await user.click(signIn);
    expect(onSignIn).toHaveBeenCalled();
  });

  it('shows an eligibility failure on the step and offers no button', async () => {
    const { user } = setup({
      options: {
        failures: { 'Eligibility.checkMyEligibility': 'PW_Error_Not_Found' },
      },
    });
    await openShift(user);
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['shared.error.notFound']
    );
    expect(screen.queryByRole('button', { name: 'Sign up' })).toBeNull();
  });

  it('shows a list failure with a retry', async () => {
    let fail = true;
    const { user } = setup({
      options: {
        handlers: {
          'ShiftGeneration.listOpenShifts': () =>
            fail
              ? Promise.reject(new Error('network'))
              : Promise.resolve([SHIFT]),
        },
      },
    });
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['shared.error.unexpected']
    );
    fail = false;
    await user.click(screen.getByRole('button', { name: 'Try again' }));
    expect(
      await screen.findByRole('button', { name: SHIFT.roleName })
    ).toBeInTheDocument();
  });

  it('Back returns to the list and puts focus on the shift', async () => {
    const { user } = setup();
    await openShift(user);
    await user.click(
      screen.getByRole('button', { name: en['signUp.details.back'] })
    );
    await waitFor(() =>
      expect(document.activeElement).toHaveTextContent(SHIFT.roleName)
    );
  });

  describe('group sign-up (Assignment.claimShiftForMembers)', () => {
    const members = [
      { contactId: '003PW0000000000001', name: 'Ben Cole' },
      { contactId: '003PW0000000000002', name: 'Cal Diaz' },
    ];

    it('calls Assignment.claimShiftForMembers through the generated client and shows its answer', async () => {
      const { transport, user } = setup({
        members,
        options: {
          handlers: {
            'Assignment.claimShiftForMembers': () =>
              Promise.resolve([
                sample('AssignmentResult', {
                  contactId: members[0]!.contactId,
                  status: 'Confirmed',
                  reasons: [],
                }),
                sample('AssignmentResult', {
                  contactId: members[1]!.contactId,
                  status: 'Waitlisted',
                  reasons: [],
                }),
              ]),
          },
        },
      });
      await openShift(user);
      await user.click(
        await screen.findByRole('button', { name: en['signUp.group.action'] })
      );
      expect(await screen.findByRole('alert')).toHaveTextContent(
        en['signUp.group.pickOne']
      );
      await user.click(screen.getByRole('checkbox', { name: 'Ben Cole' }));
      await user.click(screen.getByRole('checkbox', { name: 'Cal Diaz' }));
      await user.click(screen.getByRole('checkbox', { name: 'Cal Diaz' }));
      await user.click(screen.getByRole('checkbox', { name: 'Cal Diaz' }));
      await user.click(
        screen.getByRole('button', { name: en['signUp.group.action'] })
      );
      expect(
        await screen.findByText('Ben Cole: signed up')
      ).toBeInTheDocument();
      expect(screen.getByText('Cal Diaz: on the waitlist')).toBeInTheDocument();
      expect(
        transport.calls.find(
          call => call.key === 'Assignment.claimShiftForMembers'
        )?.input
      ).toEqual({
        shiftId: SHIFT.shiftId,
        contactIds: [members[0]!.contactId, members[1]!.contactId],
      });
    });

    it('shows why a member could not go, and an earlier request that still waits', async () => {
      const { user } = setup({
        members,
        options: {
          handlers: {
            'Assignment.claimShiftForMembers': () =>
              Promise.resolve([
                sample('AssignmentResult', {
                  contactId: members[0]!.contactId,
                  assignmentId: null,
                  status: 'Requested',
                  reasons: [
                    reason({
                      code: 'MissingWaiver',
                      actionUrl: '#/waivers/sign',
                    }),
                  ],
                }),
                sample('AssignmentResult', {
                  contactId: members[1]!.contactId,
                  assignmentId: 'a0QPW0000000000002',
                  status: 'Requested',
                  reasons: [],
                }),
              ]),
          },
        },
      });
      await openShift(user);
      await user.click(
        await screen.findByRole('checkbox', { name: 'Ben Cole' })
      );
      await user.click(screen.getByRole('checkbox', { name: 'Cal Diaz' }));
      await user.click(
        screen.getByRole('button', { name: en['signUp.group.action'] })
      );
      expect(
        await screen.findByText('Ben Cole: not signed up yet')
      ).toBeInTheDocument();
      expect(
        screen.getByText(en['signUp.reason.missingWaiver'])
      ).toBeInTheDocument();
      expect(
        screen.getByRole('link', { name: en['signUp.reasonAction.waiver'] })
      ).toHaveAttribute('href', '#/waivers/sign');
      expect(
        screen.getByText('Cal Diaz: waiting for a coordinator')
      ).toBeInTheDocument();
    });

    it('shows a group failure on the step', async () => {
      const { user } = setup({
        members,
        options: {
          failures: {
            'Assignment.claimShiftForMembers': 'PW_Error_Validation',
          },
        },
      });
      await openShift(user);
      await user.click(
        await screen.findByRole('checkbox', { name: 'Ben Cole' })
      );
      await user.click(
        screen.getByRole('button', { name: en['signUp.group.action'] })
      );
      expect(await screen.findByRole('alert')).toHaveTextContent(
        en['shared.error.validation']
      );
    });
  });

  describe('guest security', () => {
    it('with no session the page sends the person to Sign in and calls no signed-in operation', async () => {
      const { transport, onSignIn } = setup({ signedIn: false });
      expect(onSignIn).toHaveBeenCalledTimes(1);
      expect(
        screen.getByRole('button', { name: 'Sign in' })
      ).toBeInTheDocument();
      await new Promise(resolve => setTimeout(resolve, 0));
      expect(transport.calls).toEqual([]);
    });

    it('a 401 answer clears the stored session and shows Sign in', async () => {
      const fetch = vi.fn(() =>
        Promise.resolve(
          new Response(
            JSON.stringify({ labelKey: 'PW_Error_Not_Authorized' }),
            {
              status: 401,
            }
          )
        )
      );
      const client = createPortalClient(
        createFetchTransport({
          apiPath: '/volunteer',
          session: () => 'stale',
          fetch,
        })
      );
      const { onSessionExpired } = setup({ client });
      expect(
        await screen.findByRole('button', { name: 'Sign in' })
      ).toBeInTheDocument();
      expect(onSessionExpired).toHaveBeenCalledTimes(1);
      expect(screen.getByRole('alert')).toHaveTextContent(
        en['shared.error.notAuthorized']
      );
    });

    it('the session goes only in the POST body, never in a URL or a log line', async () => {
      const KEY = 'session-key-that-must-not-leak';
      const logs = [
        vi.spyOn(console, 'log'),
        vi.spyOn(console, 'info'),
        vi.spyOn(console, 'warn'),
        vi.spyOn(console, 'error'),
        vi.spyOn(console, 'debug'),
      ];
      const answers: Record<string, unknown> = {
        listOpenShifts: [SHIFT],
        checkMyEligibility: [
          sample('EligibilityResult', {
            shiftId: SHIFT.shiftId,
            eligible: true,
            reasons: [],
          }),
        ],
        claimShift: sample('AssignmentResult', {
          status: 'Confirmed',
          reasons: [],
        }),
      };
      const fetch = vi.fn<
        (url: string, init: RequestInit) => Promise<Response>
      >(url => {
        const op = url.split('/').pop() ?? '';
        return Promise.resolve(
          new Response(JSON.stringify(answers[op] ?? null))
        );
      });
      const client = createPortalClient(
        createFetchTransport({
          apiPath: '/volunteer',
          session: () => KEY,
          fetch: fetch as unknown as typeof globalThis.fetch,
        })
      );
      const { user } = setup({ client });
      await openShift(user);
      await user.click(await screen.findByRole('button', { name: 'Sign up' }));
      await screen.findByText(en['signUp.done.title']);
      expect(fetch.mock.calls.length).toBeGreaterThanOrEqual(3);
      for (const [url, init] of fetch.mock.calls) {
        expect(url).not.toContain(KEY);
        expect(init.method).toBe('POST');
        const body = JSON.parse(String(init.body)) as Record<string, unknown>;
        if (!url.endsWith('/listOpenShifts')) expect(body['session']).toBe(KEY);
      }
      for (const log of logs) {
        for (const args of log.mock.calls) {
          expect(JSON.stringify(args)).not.toContain(KEY);
        }
      }
      expect(window.location.href).not.toContain(KEY);
      expect(document.body.innerHTML).not.toContain(KEY);
    });
  });

  describe('a list of 200 rows from listOpenShifts stays usable', () => {
    it('is paged, sorted, and reachable by keyboard', async () => {
      const many = shifts(200);
      const { user } = setup({
        options: {
          handlers: {
            'ShiftGeneration.listOpenShifts': () =>
              Promise.resolve([...many].reverse()),
          },
        },
      });
      await screen.findByRole('button', { name: 'Shift 1' });
      expect(screen.getAllByRole('row')).toHaveLength(26);
      expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
      expect(
        screen.getByRole('button', { name: 'Previous page' })
      ).toBeDisabled();
      await user.click(screen.getByRole('button', { name: 'Next page' }));
      expect(screen.getByText('Page 2 of 8')).toBeInTheDocument();
      expect(
        screen.getByRole('button', { name: 'Shift 26' })
      ).toBeInTheDocument();
      await user.click(screen.getByRole('button', { name: 'Previous page' }));
      await user.selectOptions(screen.getByLabelText('Sort by date'), 'latest');
      expect(
        screen.getByRole('button', { name: 'Shift 200' })
      ).toBeInTheDocument();
      expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
      for (let page = 1; page < 8; page += 1) {
        await user.click(screen.getByRole('button', { name: 'Next page' }));
      }
      expect(screen.getByRole('button', { name: 'Next page' })).toBeDisabled();
      expect(
        screen.getByRole('button', { name: 'Shift 1' })
      ).toBeInTheDocument();

      // Keyboard only: Tab reaches a shift and Enter opens it.
      await user.selectOptions(
        screen.getByLabelText('Sort by date'),
        'soonest'
      );
      (screen.getByLabelText('Sort by date') as HTMLElement).focus();
      await user.tab();
      expect(document.activeElement).toHaveTextContent('Shift 1');
      await user.keyboard('{Enter}');
      expect(
        await screen.findByRole('button', { name: 'Sign up' })
      ).toBeInTheDocument();
    });
  });

  it('keyboard-only: every control is reachable; axe finds no WCAG 2.1 AA violations', async () => {
    const { user, view } = setup({
      members: [{ contactId: '003PW0000000000001', name: 'Ben Cole' }],
    });
    await screen.findByRole('button', { name: SHIFT.roleName });
    await expectNoAxeViolations(view.container);
    await user.tab();
    expect(document.activeElement).toBe(screen.getByLabelText('Sort by date'));
    await user.tab();
    expect(document.activeElement).toHaveTextContent(SHIFT.roleName);
    await user.keyboard('{Enter}');
    await screen.findByRole('button', { name: 'Sign up' });
    await expectNoAxeViolations(view.container);
    await user.tab();
    expect(document.activeElement).toHaveTextContent(en['signUp.details.back']);
    await user.tab();
    expect(document.activeElement).toHaveTextContent('Sign up');
    await user.keyboard('{Enter}');
    expect(
      await screen.findByText(en['signUp.done.title'])
    ).toBeInTheDocument();
    await expectNoAxeViolations(view.container);
  });

  it('every string comes from the message catalog; no hard-coded text', async () => {
    setup({ locale: 'es' });
    expect(
      await screen.findByRole('heading', {
        level: 1,
        name: 'Inscríbete en un turno',
      })
    ).toBeInTheDocument();
    expect(screen.queryByText(en['signUp.intro'])).toBeNull();
    expect(screen.getByText('Quedan 3 lugares')).toBeInTheDocument();
  });
});

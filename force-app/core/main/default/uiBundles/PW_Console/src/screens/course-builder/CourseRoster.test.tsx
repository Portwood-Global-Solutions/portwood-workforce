import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  type CourseEnrollmentView,
  type CourseResultInput,
  type PersonSummary,
  type RecordResult,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { en } from '@/i18n/generated/catalog';
import { renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import { CourseRosterScreen } from './CourseRosterScreen';
import { CoursesScreen } from './CoursesScreen';
import {
  coursePath,
  errorKey,
  outcomeOf,
  ROSTER_PAGE_SIZE,
  today,
  toResults,
} from './courseRoster';

const COURSE_ID = 'a0PPW0000000000001';
const idOf = (n: number) => `a0PPW${String(n + 100).padStart(13, '0')}`;
const contactOf = (n: number) => `003PW${String(n).padStart(13, '0')}`;

function person(
  n: number,
  name: string,
  overrides: Partial<CourseEnrollmentView> = {}
): CourseEnrollmentView {
  return {
    enrollmentId: idOf(n),
    contactId: contactOf(n),
    name,
    status: 'Enrolled',
    score: null,
    attempts: 0,
    passedOn: null,
    ...overrides,
  };
}

const ANA = person(1, 'Ana Ruiz');
const BEN = person(2, 'Ben Cole');
const CARA = person(3, 'Cara Diaz');

const found = (n: number, name: string): PersonSummary => ({
  contactId: contactOf(n),
  name,
});

const savedAll = (ids: string[]): RecordResult[] =>
  ids.map(recordId => ({ recordId, success: true }));

function setup(
  roster: () => CourseEnrollmentView[],
  options: MockTransportOptions = {}
) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Training.listCourses': () => [
        sample('CourseView', { courseId: COURSE_ID, name: 'Safe Lifting' }),
      ],
      'Training.listCourseRoster': () => roster(),
      ...options.handlers,
    },
  });
  const view = renderWithProviders(
    <CourseRosterScreen
      client={createConsoleClient(transport)}
      courseId={COURSE_ID}
    />,
    { route: coursePath(COURSE_ID) }
  );
  return { transport, view };
}

const callsOf = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

describe('Manage who takes a course (TRN-008)', () => {
  it('renders the fixtures through listCourseRoster', async () => {
    const transport = createMockTransport();
    const view = renderWithProviders(
      <CourseRosterScreen
        client={createConsoleClient(transport)}
        courseId={COURSE_ID}
      />,
      { route: coursePath(COURSE_ID) }
    );
    expect(await screen.findByText('Sample name')).toBeInTheDocument();
    expect(callsOf(transport, 'Training.listCourseRoster')[0]?.input).toEqual({
      courseId: COURSE_ID,
    });
    await expectNoAxeViolations(view.container);
  });

  it('finds volunteers with listPeople and enrolls them with enrollInCourse', async () => {
    const user = userEvent.setup();
    let roster: CourseEnrollmentView[] = [];
    const { transport } = setup(() => roster, {
      handlers: {
        'People.listPeople': ({ query }) => ({
          people:
            query.text === 'Ruiz'
              ? [found(1, 'Ana Ruiz')]
              : [found(2, 'Ben Cole')],
          pageNumber: 1,
          hasMore: false,
        }),
        'Training.enrollInCourse': ({ contactIds }) => {
          roster = [ANA, BEN];
          return savedAll(contactIds);
        },
      },
    });
    expect(
      await screen.findByRole('heading', { level: 1, name: 'Safe Lifting' })
    ).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /Enroll people/ }));
    const dialog = await screen.findByRole('dialog');
    await expectNoAxeViolations(document.body);
    const search = within(dialog).getByLabelText(/Name or email/);
    await user.type(search, 'Ruiz{Enter}');
    await user.click(await within(dialog).findByLabelText('Pick Ana Ruiz'));
    await user.clear(search);
    await user.type(search, 'Cole{Enter}');
    await user.click(await within(dialog).findByLabelText('Pick Ben Cole'));
    expect(within(dialog).getByText('2 people picked')).toBeInTheDocument();
    await user.click(within(dialog).getByRole('button', { name: 'Enroll' }));
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
    expect(callsOf(transport, 'People.listPeople')[0]?.input).toEqual({
      query: { text: 'Ruiz', pageSize: 25 },
    });
    expect(callsOf(transport, 'Training.enrollInCourse')[0]?.input).toEqual({
      courseId: COURSE_ID,
      contactIds: [contactOf(1), contactOf(2)],
    });
    expect(
      await screen.findByText('2 people enrolled. We emailed them the link.')
    ).toBeInTheDocument();
    expect(await screen.findByText('Ana Ruiz')).toBeInTheDocument();
    expect(callsOf(transport, 'Training.listCourseRoster')).toHaveLength(2);
  });

  it('asks for 2 letters before it searches', async () => {
    const user = userEvent.setup();
    const { transport } = setup(() => []);
    await user.click(
      await screen.findByRole('button', { name: /Enroll people/ })
    );
    const dialog = await screen.findByRole('dialog');
    await user.type(within(dialog).getByLabelText(/Name or email/), 'R{Enter}');
    expect(within(dialog).getByLabelText(/Name or email/)).toHaveAttribute(
      'aria-invalid',
      'true'
    );
    expect(callsOf(transport, 'People.listPeople')).toHaveLength(0);
  });

  it('shows PW_Error_Not_Found when the course was removed while enrolling', async () => {
    const user = userEvent.setup();
    const { transport } = setup(() => [], {
      handlers: {
        'People.listPeople': () => ({
          people: [found(1, 'Ana Ruiz')],
          pageNumber: 1,
          hasMore: false,
        }),
      },
      failures: { 'Training.enrollInCourse': 'PW_Error_Not_Found' },
    });
    await user.click(
      await screen.findByRole('button', { name: /Enroll people/ })
    );
    const dialog = await screen.findByRole('dialog');
    await user.type(
      within(dialog).getByLabelText(/Name or email/),
      'Ana{Enter}'
    );
    await user.click(await within(dialog).findByLabelText('Pick Ana Ruiz'));
    await user.click(within(dialog).getByRole('button', { name: 'Enroll' }));
    expect(await within(dialog).findByRole('alert')).toHaveTextContent(
      en['shared.error.notFound']
    );
    expect(callsOf(transport, 'Training.enrollInCourse')).toHaveLength(1);
  });

  it('records in-person results with recordCourseResults', async () => {
    const user = userEvent.setup();
    let roster = [ANA, BEN, CARA];
    const { transport } = setup(() => roster, {
      handlers: {
        'Training.recordCourseResults': ({ results }) => {
          roster = [
            { ...ANA, status: 'Passed', passedOn: today() },
            { ...BEN, status: 'Passed', passedOn: today() },
            { ...CARA, status: 'Failed' },
          ];
          return savedAll(results.map(r => r.enrollmentId));
        },
      },
    });
    expect(await screen.findByText('3 enrolled, 0 passed')).toBeInTheDocument();
    for (const name of ['Ana Ruiz', 'Ben Cole', 'Cara Diaz']) {
      await user.click(screen.getByRole('checkbox', { name: `Pick ${name}` }));
    }
    await user.click(screen.getByRole('button', { name: /Record results/ }));
    const dialog = await screen.findByRole('dialog');
    const cara = within(dialog).getByRole('group', {
      name: /Result for Cara Diaz/,
    });
    await user.click(within(cara).getByRole('radio', { name: 'Did not pass' }));
    await user.type(within(dialog).getByLabelText(/Score for Ana Ruiz/), '95');
    await user.click(
      within(dialog).getByRole('button', { name: /Save results/ })
    );
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
    const sent = callsOf(transport, 'Training.recordCourseResults')[0]
      ?.input as { results: CourseResultInput[] };
    expect(sent.results).toEqual([
      {
        enrollmentId: ANA.enrollmentId,
        status: 'Passed',
        score: 95,
        completedOn: today(),
      },
      {
        enrollmentId: BEN.enrollmentId,
        status: 'Passed',
        score: null,
        completedOn: today(),
      },
      {
        enrollmentId: CARA.enrollmentId,
        status: 'Failed',
        score: null,
        completedOn: today(),
      },
    ]);
    expect(await screen.findByText('3 enrolled, 2 passed')).toBeInTheDocument();
    expect(screen.getByText('3 results saved.')).toBeInTheDocument();
  });

  it('refuses a score outside 0 to 100 on the step', async () => {
    const user = userEvent.setup();
    const { transport } = setup(() => [ANA]);
    await user.click(
      await screen.findByRole('checkbox', { name: 'Pick Ana Ruiz' })
    );
    await user.click(screen.getByRole('button', { name: /Record results/ }));
    const dialog = await screen.findByRole('dialog');
    await user.type(within(dialog).getByLabelText(/Score for Ana Ruiz/), '120');
    await user.click(
      within(dialog).getByRole('button', { name: /Save results/ })
    );
    expect(await within(dialog).findByRole('alert')).toHaveTextContent(
      en['shared.error.validation']
    );
    expect(callsOf(transport, 'Training.recordCourseResults')).toHaveLength(0);
  });

  it('gives more quiz tries with grantQuizTries', async () => {
    const user = userEvent.setup();
    let roster: CourseEnrollmentView[] = [
      { ...ANA, status: 'Failed', attempts: 3, score: 40 },
    ];
    const { transport } = setup(() => roster, {
      handlers: {
        'Training.grantQuizTries': ({ enrollmentIds }) => {
          roster = [{ ...ANA, status: 'Enrolled', attempts: 0, score: 40 }];
          return savedAll(enrollmentIds);
        },
      },
    });
    const row = (
      await screen.findByRole('rowheader', { name: 'Ana Ruiz' })
    ).closest('tr') as HTMLElement;
    expect(row).toHaveTextContent(en['courses.status.failed']);
    await user.click(within(row).getByRole('checkbox'));
    await user.click(screen.getByRole('button', { name: /Give more tries/ }));
    expect(
      await screen.findByText('Ana Ruiz can take the quiz again.')
    ).toBeInTheDocument();
    expect(callsOf(transport, 'Training.grantQuizTries')[0]?.input).toEqual({
      enrollmentIds: [ANA.enrollmentId],
    });
    await waitFor(() =>
      expect(
        screen.getByRole('rowheader', { name: 'Ana Ruiz' }).closest('tr')
      ).toHaveTextContent(en['courses.status.enrolled'])
    );
  });

  it('shows PW_Error_Too_Many in plain words when an operation fails with it', async () => {
    const user = userEvent.setup();
    setup(() => [ANA], {
      failures: { 'Training.grantQuizTries': 'PW_Error_Too_Many' },
    });
    await user.click(
      await screen.findByRole('checkbox', { name: 'Pick Ana Ruiz' })
    );
    await user.click(screen.getByRole('button', { name: /Give more tries/ }));
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['shared.error.tooMany']
    );
  });

  it('says plainly when one person was not changed', async () => {
    const user = userEvent.setup();
    setup(() => [ANA, BEN], {
      handlers: {
        'Training.grantQuizTries': ({ enrollmentIds }) =>
          enrollmentIds.map((recordId, i) => ({
            recordId,
            success: i > 0,
            errorKey: i > 0 ? null : 'PW_Error_Not_Authorized',
          })),
      },
    });
    await user.click(
      await screen.findByRole('checkbox', { name: 'Pick Ana Ruiz' })
    );
    await user.click(screen.getByRole('checkbox', { name: 'Pick Ben Cole' }));
    await user.click(screen.getByRole('button', { name: /Give more tries/ }));
    expect(
      await screen.findByText(
        `1 was not changed: ${en['shared.error.notAuthorized']}`
      )
    ).toBeInTheDocument();
  });

  it('shows PW_Error_Not_Found in plain words when the course was removed', async () => {
    setup(() => [], {
      failures: { 'Training.listCourseRoster': 'PW_Error_Not_Found' },
    });
    expect(
      await screen.findByText(en['shared.error.notFound'])
    ).toBeInTheDocument();
    expect(
      screen.getByRole('button', { name: /Try again/ })
    ).toBeInTheDocument();
  });

  it('keeps a roster of 2,000 usable: paged, in name order, by keyboard', async () => {
    const user = userEvent.setup();
    const many = Array.from({ length: 2000 }, (_, i) =>
      person(i, `Person ${String(i + 1).padStart(4, '0')}`)
    );
    setup(() => many);
    expect(await screen.findByText('Person 0001')).toBeInTheDocument();
    expect(screen.getAllByRole('row')).toHaveLength(ROSTER_PAGE_SIZE + 1);
    expect(screen.getByText('Page 1 of 80')).toBeInTheDocument();
    expect(screen.getByText('2,000 enrolled, 0 passed')).toBeInTheDocument();
    const next = screen.getByRole('button', { name: /Next/ });
    next.focus();
    await user.keyboard('{Enter}');
    expect(await screen.findByText('Person 0026')).toBeInTheDocument();
    expect(screen.getByText('Page 2 of 80')).toBeInTheDocument();
  });

  it('enrolls with the keyboard alone', async () => {
    const user = userEvent.setup();
    const { transport } = setup(() => [], {
      handlers: {
        'People.listPeople': () => ({
          people: [found(1, 'Ana Ruiz')],
          pageNumber: 1,
          hasMore: false,
        }),
        'Training.enrollInCourse': ({ contactIds }) => savedAll(contactIds),
      },
    });
    const open = await screen.findByRole('button', { name: /Enroll people/ });
    open.focus();
    await user.keyboard('{Enter}');
    const dialog = await screen.findByRole('dialog');
    const search = within(dialog).getByLabelText(/Name or email/);
    search.focus();
    await user.keyboard('Ana{Enter}');
    const pick = await within(dialog).findByLabelText('Pick Ana Ruiz');
    pick.focus();
    await user.keyboard(' ');
    const enroll = within(dialog).getByRole('button', { name: 'Enroll' });
    for (let tab = 0; tab < 10 && document.activeElement !== enroll; tab++) {
      await user.tab();
    }
    expect(enroll).toHaveFocus();
    await user.keyboard('{Enter}');
    await waitFor(() =>
      expect(callsOf(transport, 'Training.enrollInCourse')).toHaveLength(1)
    );
  });

  it('opens a course page from the Training list', async () => {
    const transport = createMockTransport({
      handlers: {
        'Training.listCourses': () => [
          sample('CourseView', { courseId: COURSE_ID, name: 'Safe Lifting' }),
        ],
      },
    });
    renderWithProviders(
      <CoursesScreen client={createConsoleClient(transport)} />,
      { route: '/training' }
    );
    expect(
      await screen.findByRole('link', { name: /Open Safe Lifting/ })
    ).toHaveAttribute('href', coursePath(COURSE_ID));
  });

  it('reads scores, dates, and results plainly', () => {
    expect(today(new Date(2027, 0, 9))).toBe('2027-01-09');
    const answers = new Map([
      [ANA.enrollmentId, { passed: true, score: ' 80 ' }],
    ]);
    expect(toResults(answers, '2027-01-09')).toEqual([
      {
        enrollmentId: ANA.enrollmentId,
        status: 'Passed',
        score: 80,
        completedOn: '2027-01-09',
      },
    ]);
    expect(toResults(answers, '')).toBeNull();
    expect(
      toResults(
        new Map([[ANA.enrollmentId, { passed: false, score: '7.5' }]]),
        '2027-01-09'
      )
    ).toBeNull();
    expect(outcomeOf(savedAll([ANA.enrollmentId]))).toEqual({
      saved: 1,
      failed: 0,
      reason: null,
    });
    expect(errorKey('PW_Error_Too_Many')).toBe('shared.error.tooMany');
    expect(errorKey(new Error('x'))).toBe('shared.error.unexpected');
  });
});

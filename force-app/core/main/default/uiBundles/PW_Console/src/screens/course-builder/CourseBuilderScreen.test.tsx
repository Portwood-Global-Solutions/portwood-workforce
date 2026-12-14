import { screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  type CourseDraft,
  type CourseView,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { createTranslator } from '@/i18n';
import { en } from '@/i18n/generated/catalog';
import { renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import {
  expectBlueButtonReachesPublish,
  expectKeyboardOnlyReachesPublish,
} from '@/wizard/testing';
import { CoursesScreen, COURSES_PAGE_SIZE } from './CoursesScreen';
import { CourseWizardScreen } from './CourseWizardScreen';
import {
  asksQuestion,
  createCourseWizard,
  optionLines,
  toCourseDraft,
  type CourseAnswers,
} from './courseWizard';

const COURSE_ID = 'a0PPW0000000000001';

function course(overrides: Partial<CourseView> = {}): CourseView {
  return sample('CourseView', overrides) as CourseView;
}

function setupWizard(options: MockTransportOptions = {}) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Training.saveCourse': ({ draft }) =>
        course({
          courseId: COURSE_ID,
          name: draft.name,
          questionCount: draft.questions.length,
          enrolled: 0,
          passed: 0,
        }),
      ...options.handlers,
    },
  });
  renderWithProviders(
    <CourseWizardScreen client={createConsoleClient(transport)} />,
    { route: '/training/new' }
  );
  return transport;
}

function setupList(options: MockTransportOptions = {}) {
  const transport = createMockTransport(options);
  const view = renderWithProviders(
    <CoursesScreen client={createConsoleClient(transport)} />,
    { route: '/training' }
  );
  return { transport, view };
}

const saves = (transport: ReturnType<typeof createMockTransport>) =>
  transport.calls.filter(call => call.key === 'Training.saveCourse');

const question = (n: number) => ({
  [`prompt${n}`]: `Question ${n}?`,
  [`options${n}`]: 'Right\nWrong',
});

const answer = (n: number, more: boolean) => ({
  [`right${n}`]: '0',
  ...(more ? { [`more${n}`]: true } : {}),
});

describe('New course wizard (TRN-003)', () => {
  it('passes the blue-button test and publishes through saveCourse', async () => {
    let transport!: ReturnType<typeof createMockTransport>;
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = setupWizard();
      },
      answers: { name: { name: 'Safe Lifting' } },
    });
    expect(visited).toEqual(['name', 'content', 'quiz', 'valid', 'review']);
    expect(saves(transport)[0]?.input).toEqual({
      draft: {
        name: 'Safe Lifting',
        delivery: 'Video',
        questions: [],
      },
    });
    expect(
      screen.getByText('Safe Lifting is ready. People can take it now.')
    ).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: /See all courses/ })
    ).toHaveAttribute('href', '/training');
  });

  it('passes the keyboard-only test', async () => {
    const { visited } = await expectKeyboardOnlyReachesPublish({
      render: () => setupWizard(),
      answers: { name: { name: 'Safe Lifting' } },
    });
    expect(visited.at(-1)).toBe('review');
  });

  it('publishes a video course with a three-question quiz and a passing score of 80', async () => {
    let transport!: ReturnType<typeof createMockTransport>;
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = setupWizard();
      },
      answers: {
        name: { name: 'Safe Lifting' },
        content: { contentUrl: 'https://example.org/lifting' },
        quiz: { hasQuiz: 'yes' },
        q1: question(1),
        a1: answer(1, true),
        q2: question(2),
        a2: answer(2, true),
        q3: question(3),
        a3: answer(3, false),
        score: { passingScore: '80' },
      },
    });
    expect(visited).toEqual([
      'name',
      'content',
      'quiz',
      'q1',
      'a1',
      'q2',
      'a2',
      'q3',
      'a3',
      'score',
      'valid',
      'review',
    ]);
    const draft = (
      saves(transport)[0]?.input as { draft: CourseDraft } | undefined
    )?.draft;
    expect(draft?.passingScore).toBe(80);
    expect(draft?.contentUrl).toBe('https://example.org/lifting');
    expect(draft?.questions).toHaveLength(3);
    expect(draft?.questions[0]).toEqual({
      prompt: 'Question 1?',
      options: ['Right', 'Wrong'],
      correctIndex: 0,
    });
  });

  it('reads the course back on the review step', async () => {
    const user = userEvent.setup();
    const transport = setupWizard();
    await user.type(
      await screen.findByLabelText(en['courses.wizard.name.field']),
      'Safe Lifting'
    );
    for (let step = 0; step < 4; step++) {
      await user.click(screen.getByRole('button', { name: /Next/ }));
      await screen.findByRole('button', { name: /Next|Publish/ });
    }
    expect(await screen.findByText('Safe Lifting.')).toBeInTheDocument();
    expect(screen.getByText('Taught by: Video.')).toBeInTheDocument();
    expect(screen.getByText('No quiz.')).toBeInTheDocument();
    expect(screen.getByText('A pass never runs out.')).toBeInTheDocument();
    expect(saves(transport)).toHaveLength(0);
  });

  it('shows what to fix on the step: no passing score, no questions, a bad link, too few answers', () => {
    const steps = createCourseWizard({
      client: createConsoleClient(createMockTransport()),
    }).steps;
    const i18n = createTranslator('en', { strict: true });
    const check = (id: string, answers: CourseAnswers) =>
      steps
        .find(step => step.id === id)
        ?.validate?.(answers, i18n)
        .map(issue => issue.key);

    expect(check('score', { hasQuiz: 'yes', passingScore: ' ' })).toEqual([
      'training.error.noMinScore',
    ]);
    expect(check('quiz', { delivery: 'Quiz Only', hasQuiz: 'no' })).toEqual([
      'training.error.noQuestions',
    ]);
    expect(check('content', { contentUrl: 'javascript:alert(1)' })).toEqual([
      'courses.wizard.content.badLink',
    ]);
    expect(check('q1', { options1: 'Only one' })).toEqual([
      'courses.wizard.question.fewOptions',
    ]);
    expect(check('score', { hasQuiz: 'yes', passingScore: '80' })).toEqual([]);
  });

  it('turns the answers into a CourseDraft', () => {
    const answers: CourseAnswers = {
      name: '  Food Safety ',
      delivery: 'Quiz Only',
      hasQuiz: 'yes',
      ...question(1),
      ...answer(1, true),
      ...question(2),
      ...answer(2, false),
      ...question(3),
      passingScore: '70',
      validForMonths: '24',
    };
    expect(asksQuestion(answers, 3)).toBe(false);
    expect(optionLines(' a \n\n b ')).toEqual(['a', 'b']);
    expect(toCourseDraft(answers)).toMatchObject({
      name: 'Food Safety',
      delivery: 'Quiz Only',
      passingScore: 70,
      validForMonths: 24,
    });
    expect(toCourseDraft(answers).questions).toHaveLength(2);
    expect(
      toCourseDraft({ ...answers, hasQuiz: 'no' }).passingScore
    ).toBeUndefined();
  });

  it('keeps the answers and does not finish when saveCourse refuses', async () => {
    const user = userEvent.setup();
    const transport = setupWizard({
      failures: { 'Training.saveCourse': 'PW_Error_Validation' },
    });
    await user.type(
      await screen.findByLabelText(en['courses.wizard.name.field']),
      'Safe Lifting'
    );
    for (let step = 0; step < 5; step++) {
      await user.click(
        await screen.findByRole('button', { name: /Next|Publish/ })
      );
    }
    await waitFor(() => expect(saves(transport)).toHaveLength(1));
    expect(
      document.querySelector('[data-pw-wizard-done]')
    ).not.toBeInTheDocument();
  });
});

describe('Training list (TRN-003)', () => {
  it('shows the courses from the fixtures through listCourses', async () => {
    const { transport, view } = setupList();
    expect(await screen.findByText('Sample name')).toBeInTheDocument();
    expect(transport.calls[0]?.key).toBe('Training.listCourses');
    expect(screen.getByRole('link', { name: /New course/ })).toHaveAttribute(
      'href',
      '/training/new'
    );
    await expectNoAxeViolations(view.container);
  });

  it('pages and sorts 200 courses by name', async () => {
    const user = userEvent.setup();
    const many = Array.from({ length: 200 }, (_, i) =>
      course({
        courseId: `a0PPW${String(i).padStart(13, '0')}`,
        name: `Course ${String(200 - i).padStart(3, '0')}`,
      })
    );
    setupList({ handlers: { 'Training.listCourses': () => many } });
    expect(await screen.findByText('Course 001')).toBeInTheDocument();
    expect(screen.getAllByRole('row')).toHaveLength(COURSES_PAGE_SIZE + 1);
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    const next = screen.getByRole('button', { name: /Next/ });
    next.focus();
    await user.keyboard('{Enter}');
    expect(await screen.findByText('Course 026')).toBeInTheDocument();
    expect(screen.getByText('Page 2 of 8')).toBeInTheDocument();
  });

  it('offers Try again when listCourses fails', async () => {
    setupList({ failures: { 'Training.listCourses': 'PW_Error_Not_Found' } });
    expect(
      await screen.findByRole('button', { name: /Try again/ })
    ).toBeInTheDocument();
  });
});

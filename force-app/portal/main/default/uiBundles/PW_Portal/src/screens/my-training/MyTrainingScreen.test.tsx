import { fireEvent, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it, vi } from 'vitest';
import {
  createFetchTransport,
  createPortalClient,
  type CredentialUpload,
  type MyCourse,
  type PortalQuizQuestion,
  type QuizResult,
  type QuizSubmission,
} from '@/api/generated';
import { sample, type MockTransportOptions } from '@/api/mocks';
import { en } from '@/i18n/generated/catalog';
import { expectNoAxeViolations } from '../../test/axe';
import { renderPortal, TEST_PAGES } from '../../test/portal';
import {
  checkUpload,
  courseStatus,
  credentialStatus,
  errorKey,
  PAGE_SIZE,
  sortCourses,
} from './myTraining';
import { route } from './route';

const SIGN_IN = TEST_PAGES.filter(page => page.path === 'sign-in');
const PAGES = [route, ...SIGN_IN];
const idOf = (n: number) => `a0PPW${String(n).padStart(13, '0')}`;

function course(overrides: Partial<MyCourse> = {}): MyCourse {
  return sample('MyCourse', {
    score: null,
    completedOn: null,
    expiresOn: null,
    contentUrl: null,
    ...overrides,
  }) as MyCourse;
}

const LIFTING = course({
  enrollmentId: idOf(1),
  name: 'Safe Lifting',
  status: 'Enrolled',
  contentUrl: 'https://videos.example.org/safe-lifting',
});

const QUESTIONS: PortalQuizQuestion[] = [1, 2, 3].map(n => ({
  questionId: idOf(100 + n),
  prompt: `Question ${n}?`,
  options: ['Right', 'Wrong'],
}));

function open(options: MockTransportOptions = {}, courses = [LIFTING]) {
  return renderPortal({
    at: '/training',
    signedInAs: 'ana-key',
    pages: PAGES,
    ...options,
    handlers: {
      'Training.listMyCourses': () => structuredClone(courses),
      'Training.listMyCredentials': () => [],
      'Training.getQuiz': () => structuredClone(QUESTIONS),
      ...options.handlers,
    },
  });
}

const callsOf = (
  transport: ReturnType<typeof renderPortal>['transport'],
  key: string
) => transport.calls.filter(call => call.key === key);

async function startQuiz() {
  const user = userEvent.setup();
  await user.click(
    await screen.findByRole('button', {
      name: 'Take the quiz for Safe Lifting',
    })
  );
  await screen.findByRole('heading', { name: 'Quiz: Safe Lifting' });
  await screen.findByRole('group', { name: /Question 1/ });
  return user;
}

async function answer(
  user: ReturnType<typeof userEvent.setup>,
  numbers: number[],
  choice = 'Right'
) {
  for (const n of numbers) {
    const group = screen.getByRole('group', {
      name: new RegExp(`Question ${n}`),
    });
    await user.click(within(group).getByRole('radio', { name: choice }));
  }
}

function fileOf(bytes: number, name = 'first-aid.jpg') {
  return new File([new Uint8Array(bytes)], name, { type: 'image/jpeg' });
}

async function openUpload() {
  const user = userEvent.setup();
  await user.click(await screen.findByRole('button', { name: /Upload/ }));
  return { user, dialog: await screen.findByRole('dialog') };
}

async function fillUpload(
  user: ReturnType<typeof userEvent.setup>,
  dialog: HTMLElement,
  { name = 'First Aid Card', file = fileOf(200 * 1024) } = {}
) {
  if (name) await user.type(within(dialog).getByLabelText(/^Name/), name);
  fireEvent.change(within(dialog).getByLabelText(/Issued on/), {
    target: { value: '2026-12-01' },
  });
  fireEvent.change(within(dialog).getByLabelText(/Expires on/), {
    target: { value: '2028-12-01' },
  });
  await user.upload(within(dialog).getByLabelText(/Photo or file/), file);
}

describe('My training (TRN-005)', () => {
  it('is a signed-in page at #/training in the menu', async () => {
    expect(route).toMatchObject({
      path: 'training',
      access: 'signedIn',
      menu: { labelKey: 'myTraining.menu', icon: 'list' },
    });
    open();
    const menu = await screen.findByRole('navigation', { name: 'Portal menu' });
    expect(
      within(menu).getByRole('link', { name: /Training/ })
    ).toHaveAttribute('href', '/training');
  });

  it('renders the fixtures through listMyCourses and listMyCredentials', async () => {
    const { transport, container } = renderPortal({
      at: '/training',
      signedInAs: 'ana-key',
      pages: PAGES,
    });
    expect(
      await screen.findByRole('button', {
        name: 'Take the quiz for Sample name',
      })
    ).toBeInTheDocument();
    const keys = transport.calls.map(call => call.key);
    expect(keys).toContain('Training.listMyCourses');
    expect(keys).toContain('Training.listMyCredentials');
    expect(
      screen.getByText(en['myTraining.credentials.pending'])
    ).toBeVisible();
    await expectNoAxeViolations(container);
  });

  it('passes a quiz through getQuiz and submitQuiz, and shows the course as complete', async () => {
    let passed = false;
    const { transport, container } = open({
      handlers: {
        'Training.listMyCourses': () => [
          passed
            ? {
                ...LIFTING,
                status: 'Passed',
                score: 100,
                expiresOn: '2027-12-13',
              }
            : LIFTING,
        ],
        'Training.submitQuiz': (): QuizResult => {
          passed = true;
          return { passed: true, score: 100, expiresOn: '2027-12-13' };
        },
      },
    });
    expect(
      await screen.findByRole('link', { name: 'Open Safe Lifting' })
    ).toHaveAttribute('target', '_blank');
    const user = await startQuiz();
    expect(
      JSON.stringify(callsOf(transport, 'Training.getQuiz')[0]?.input)
    ).toBe(JSON.stringify({ enrollmentId: LIFTING.enrollmentId }));
    await expectNoAxeViolations(container);
    await answer(user, [1, 2, 3]);
    await user.click(screen.getByRole('button', { name: 'Send' }));
    expect(
      await screen.findByText(/You passed with 100%. This course is complete./)
    ).toBeInTheDocument();
    expect(
      screen.getByText(/It is good until December 13, 2027./)
    ).toBeVisible();
    const sent = callsOf(transport, 'Training.submitQuiz')[0]?.input as {
      submission: QuizSubmission;
    };
    expect(sent.submission).toEqual({
      enrollmentId: LIFTING.enrollmentId,
      questionIds: QUESTIONS.map(q => q.questionId),
      answerIndexes: [0, 0, 0],
    });
    await user.click(
      screen.getByRole('button', { name: 'Back to my training' })
    );
    expect(
      await screen.findByText(en['myTraining.status.passed'])
    ).toBeVisible();
    expect(callsOf(transport, 'Training.listMyCourses')).toHaveLength(2);
    expect(screen.getByText(en['myTraining.courses.done'])).toBeVisible();
  });

  it('lets a failed quiz be tried again', async () => {
    let tries = 0;
    const { transport } = open({
      handlers: {
        'Training.submitQuiz': (): QuizResult => {
          tries += 1;
          return tries === 1
            ? { passed: false, score: 33 }
            : { passed: true, score: 100 };
        },
      },
    });
    const user = await startQuiz();
    await answer(user, [1, 2, 3], 'Wrong');
    await user.click(screen.getByRole('button', { name: 'Send' }));
    expect(
      await screen.findByText('You got 33%. That is not enough to pass yet.')
    ).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /Try again/ }));
    await screen.findByRole('group', { name: /Question 1/ });
    expect(callsOf(transport, 'Training.getQuiz')).toHaveLength(2);
    await answer(user, [1, 2, 3]);
    await user.click(screen.getByRole('button', { name: 'Send' }));
    expect(await screen.findByText(/You passed with 100%/)).toBeInTheDocument();
  });

  it('says what to fix when an answer is missing, and sends nothing', async () => {
    const { transport } = open();
    const user = await startQuiz();
    await answer(user, [1, 2]);
    await user.click(screen.getByRole('button', { name: 'Send' }));
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['training.error.answersMissing']
    );
    expect(
      within(screen.getByRole('group', { name: /Question 3/ })).getByText(
        en['training.error.answersMissing']
      )
    ).toBeVisible();
    expect(callsOf(transport, 'Training.submitQuiz')).toHaveLength(0);
  });

  it.each([
    ['getQuiz', 'PW_Error_Trn_Quiz_Closed', 'training.error.quizClosed'],
    ['getQuiz', 'PW_Error_Not_Found', 'shared.error.notFound'],
    [
      'submitQuiz',
      'PW_Error_Trn_Answers_Missing',
      'training.error.answersMissing',
    ],
    ['submitQuiz', 'PW_Error_Trn_Quiz_Closed', 'training.error.quizClosed'],
  ] as const)(
    'shows %s failing with %s in plain words on the step',
    async (operation, label, key) => {
      open({ failures: { [`Training.${operation}`]: label } });
      const user = userEvent.setup();
      await user.click(
        await screen.findByRole('button', {
          name: 'Take the quiz for Safe Lifting',
        })
      );
      if (operation === 'submitQuiz') {
        await screen.findByRole('group', { name: /Question 1/ });
        await answer(user, [1, 2, 3]);
        await user.click(screen.getByRole('button', { name: 'Send' }));
      }
      expect(await screen.findByRole('alert')).toHaveTextContent(en[key]);
    }
  );

  it('uploads a first aid card through uploadCredential and lists it as waiting', async () => {
    const { transport } = open({
      handlers: {
        'Training.uploadCredential': ({ upload }) =>
          sample('CredentialView', {
            credentialId: idOf(9),
            name: upload.name,
            credentialType: upload.credentialType,
            status: 'Pending',
          }),
      },
    });
    const { user, dialog } = await openUpload();
    await expectNoAxeViolations(document.body);
    await fillUpload(user, dialog);
    await user.click(within(dialog).getByRole('button', { name: 'Send' }));
    expect(
      await screen.findByText(
        'We got First Aid Card. A coordinator will check it soon.'
      )
    ).toBeInTheDocument();
    expect(screen.queryByRole('dialog')).toBeNull();
    const row = screen
      .getByRole('rowheader', { name: 'First Aid Card' })
      .closest('tr');
    expect(row).toHaveTextContent(en['myTraining.credentials.pending']);
    const sent = callsOf(transport, 'Training.uploadCredential')[0]?.input as {
      upload: CredentialUpload;
    };
    expect(sent.upload).toMatchObject({
      credentialType: 'Certification',
      name: 'First Aid Card',
      issuedOn: '2026-12-01',
      expiresOn: '2028-12-01',
      file: { fileName: 'first-aid.jpg' },
    });
    expect(sent.upload.file.fileBase64.length).toBe(
      Math.ceil((200 * 1024) / 3) * 4
    );
  });

  it('says to pick a smaller file over 2 MB, and sends nothing', async () => {
    const { transport } = open();
    const { user, dialog } = await openUpload();
    await fillUpload(user, dialog, { file: fileOf(2.5 * 1024 * 1024) });
    await user.click(within(dialog).getByRole('button', { name: 'Send' }));
    expect(await within(dialog).findByRole('alert')).toHaveTextContent(
      en['training.error.fileTooBig']
    );
    expect(callsOf(transport, 'Training.uploadCredential')).toHaveLength(0);
  });

  it('says what to fix when the name is empty, and sends nothing', async () => {
    const { transport } = open();
    const { user, dialog } = await openUpload();
    await fillUpload(user, dialog, { name: '' });
    await user.click(within(dialog).getByRole('button', { name: 'Send' }));
    expect(await within(dialog).findByRole('alert')).toHaveTextContent(
      en['shared.error.validation']
    );
    expect(within(dialog).getByLabelText(/^Name/)).toHaveAttribute(
      'aria-invalid',
      'true'
    );
    expect(callsOf(transport, 'Training.uploadCredential')).toHaveLength(0);
  });

  it.each([
    ['PW_Error_Validation', 'shared.error.validation'],
    ['PW_Error_Trn_File_Too_Big', 'training.error.fileTooBig'],
  ] as const)(
    'shows uploadCredential failing with %s in plain words on the step',
    async (label, key) => {
      open({ failures: { 'Training.uploadCredential': label } });
      const { user, dialog } = await openUpload();
      await fillUpload(user, dialog);
      await user.click(within(dialog).getByRole('button', { name: 'Send' }));
      expect(await within(dialog).findByRole('alert')).toHaveTextContent(
        en[key]
      );
      expect(screen.getByRole('dialog')).toBeInTheDocument();
    }
  );

  it('keeps 200 courses usable: courses to take first, paged, by keyboard', async () => {
    const user = userEvent.setup();
    const many = Array.from({ length: 200 }, (_, i) =>
      course({
        enrollmentId: idOf(i + 1),
        name: `Course ${String(i + 1).padStart(3, '0')}`,
        status: i < 150 ? 'Passed' : 'Enrolled',
      })
    );
    open({}, many);
    const table = await screen.findByRole('table', { name: /My courses/ });
    await within(table).findByText('Course 151');
    expect(within(table).getAllByRole('row')).toHaveLength(PAGE_SIZE + 1);
    expect(within(table).getAllByRole('row')[1]).toHaveTextContent(
      'Course 151'
    );
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    const next = screen.getByRole('button', { name: /Next page/ });
    next.focus();
    await user.keyboard('{Enter}');
    expect(await screen.findByText('Course 176')).toBeInTheDocument();
    expect(screen.getByText('Page 2 of 8')).toBeInTheDocument();
  });

  it('takes a quiz with the keyboard alone', async () => {
    const user = userEvent.setup();
    const { transport } = open({
      handlers: {
        'Training.submitQuiz': () => ({ passed: true, score: 100 }),
      },
    });
    const take = await screen.findByRole('button', {
      name: 'Take the quiz for Safe Lifting',
    });
    take.focus();
    await user.keyboard('{Enter}');
    const heading = await screen.findByRole('heading', {
      name: 'Quiz: Safe Lifting',
    });
    await screen.findByRole('group', { name: /Question 1/ });
    await waitFor(() => expect(heading).toHaveFocus());
    for (let n = 0; n < 3; n++) {
      await user.tab();
      await user.keyboard(' ');
    }
    await user.tab();
    expect(screen.getByRole('button', { name: 'Send' })).toHaveFocus();
    await user.keyboard('{Enter}');
    await waitFor(() =>
      expect(callsOf(transport, 'Training.submitQuiz')).toHaveLength(1)
    );
  });

  it('sends a signed-out visitor to Sign in without a signed-in call', async () => {
    const { router, transport } = renderPortal({
      at: '/training',
      pages: PAGES,
    });
    expect(await screen.findByText('Sign in page')).toBeInTheDocument();
    expect(router.state.location.pathname).toBe('/sign-in');
    const keys = transport.calls.map(call => call.key);
    expect(keys).not.toContain('Training.listMyCourses');
    expect(keys).not.toContain('Training.listMyCredentials');
  });

  it('clears the stored session on a 401 and shows Sign in', async () => {
    const { router, session } = open({
      failures: { 'Training.listMyCourses': 'PW_Error_Not_Authorized' },
    });
    expect(await screen.findByText('Sign in page')).toBeInTheDocument();
    expect(router.state.location.pathname).toBe('/sign-in');
    expect(session.get()).toBeNull();
  });

  it('sends the session only in the POST body', async () => {
    const log = vi.spyOn(console, 'log');
    const fetch = vi.fn(
      async (url: string | URL | Request, init?: RequestInit) => {
        void url;
        void init;
        return new Response(JSON.stringify([]), {
          status: 200,
          headers: { 'Content-Type': 'application/json' },
        });
      }
    );
    const client = createPortalClient(
      createFetchTransport({
        apiPath: '/volunteer',
        session: () => 'ana-secret-key',
        fetch: fetch as unknown as typeof globalThis.fetch,
      })
    );
    await client.training.listMyCourses();
    await client.training.listMyCredentials();
    for (const [url, init] of fetch.mock.calls) {
      expect(String(url)).not.toContain('ana-secret-key');
      expect(init?.method).toBe('POST');
      expect(JSON.parse(String(init?.body))).toMatchObject({
        session: 'ana-secret-key',
      });
    }
    expect(JSON.stringify(log.mock.calls)).not.toContain('ana-secret-key');
    log.mockRestore();
  });

  it('reads statuses, order, upload checks, and errors plainly', () => {
    expect(courseStatus('Failed').key).toBe('myTraining.status.failed');
    expect(credentialStatus('Valid').tone).toBe('success');
    expect(
      sortCourses([
        course({ enrollmentId: idOf(1), name: 'B', status: 'Passed' }),
        course({ enrollmentId: idOf(2), name: 'A', status: 'Passed' }),
        course({ enrollmentId: idOf(3), name: 'C', status: 'Failed' }),
      ]).map(c => c.name)
    ).toEqual(['C', 'A', 'B']);
    expect(
      checkUpload({
        credentialType: 'Training',
        name: ' ',
        issuedOn: '2026-12-01',
        expiresOn: '2026-01-01',
        file: null,
      })
    ).toEqual({
      credentialType: 'shared.error.validation',
      name: 'shared.error.validation',
      expiresOn: 'shared.error.validation',
      file: 'shared.error.validation',
    });
    expect(errorKey(new Error('x'))).toBe('shared.error.unexpected');
    const nearLimit = {
      credentialType: 'Certification',
      name: 'First Aid Card',
      issuedOn: '2026-12-01',
      expiresOn: '',
      file: fileOf(1.9 * 1024 * 1024),
    };
    expect(checkUpload(nearLimit)).toEqual({});
    expect(
      checkUpload({ ...nearLimit, file: fileOf(2.5 * 1024 * 1024) }).file
    ).toBe('training.error.fileTooBig');
  });
});

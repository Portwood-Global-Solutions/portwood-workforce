import { screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import type { ApplicationSubmission, IntakeFormView } from '@/api/generated';
import { sample, type MockTransportOptions } from '@/api/mocks';
import { expectNoAxeViolations } from '../../test/axe';
import { renderPortal } from '../../test/portal';
import { route } from './route';

/** The "Volunteer With Us" form from the INT-005 scenarios. */
const FORM: IntakeFormView = sample('IntakeFormView', {
  formId: 'a9XPW00000000012AA',
  name: 'Volunteer With Us',
  slug: 'volunteer-with-us',
  active: true,
  formStamp: 'a9XPW00000000012AA.1797230000000.stamp-from-the-server',
  questions: [
    sample('FormQuestionView', {
      questionId: 'a9YPW0000000001AAA',
      label: 'Your email',
      questionType: 'Email',
      required: true,
      sortOrder: 1,
      options: [],
      mapsToField: 'Email',
      hintText: null,
    }),
    sample('FormQuestionView', {
      questionId: 'a9YPW0000000002AAA',
      label: 'Why do you want to help?',
      questionType: 'Long Text',
      required: true,
      sortOrder: 2,
      options: [],
      mapsToField: null,
      hintText: null,
    }),
    sample('FormQuestionView', {
      questionId: 'a9YPW0000000003AAA',
      label: 'Your birthday',
      questionType: 'Date',
      required: false,
      sortOrder: 3,
      options: [],
      mapsToField: 'Birthdate',
      hintText: null,
    }),
    sample('FormQuestionView', {
      questionId: 'a9YPW0000000004AAA',
      label: 'Days you can come',
      questionType: 'Multi-Select',
      required: false,
      sortOrder: 4,
      options: ['Monday', 'Saturday'],
      mapsToField: null,
      hintText: null,
    }),
  ],
}) as IntakeFormView;

function open(options: MockTransportOptions = {}) {
  const user = userEvent.setup();
  const view = renderPortal({
    at: '/apply/volunteer-with-us',
    pages: [route],
    signedInAs: null,
    ...options,
    handlers: {
      'Intake.getPublicForm': () => structuredClone(FORM),
      'Intake.submitApplication': () => ({
        accepted: true,
        messageKey: 'apply.thanks.body',
      }),
      ...options.handlers,
    },
  });
  return { ...view, user };
}

async function fillAll(user: ReturnType<typeof userEvent.setup>) {
  await user.type(
    await screen.findByLabelText('First name', { exact: false }),
    'Eve'
  );
  await user.type(screen.getByLabelText('Last name', { exact: false }), 'Park');
  await user.type(
    screen.getByLabelText('Email', { exact: false }),
    'eve.park@example.org'
  );
  await user.type(
    screen.getByLabelText('Why do you want to help?', { exact: false }),
    'I like people.'
  );
  await user.click(screen.getByLabelText('Saturday'));
}

const callsTo = (
  transport: ReturnType<typeof open>['transport'],
  key: string
) => transport.calls.filter(call => call.key === key);

describe('Apply to volunteer (INT-005)', () => {
  it('renders from the generated fixtures on the mock transport', async () => {
    renderPortal({ at: '/apply/sample', pages: [route], signedInAs: null });
    expect(
      await screen.findByRole('button', { name: 'Send my application' })
    ).toBeInTheDocument();
  });

  it('shows the form from Intake.getPublicForm, with the email question as the Email field', async () => {
    const { transport } = open();
    expect(
      await screen.findByRole('heading', {
        level: 1,
        name: 'Volunteer With Us',
      })
    ).toBeInTheDocument();
    expect(
      screen.queryByLabelText('Your email', { exact: false })
    ).not.toBeInTheDocument();
    expect(
      screen.getByLabelText('Your birthday', { exact: false })
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Intake.getPublicForm')[0]?.input).toEqual({
      slug: 'volunteer-with-us',
    });
  });

  it('sends the application with no session and shows the thank-you', async () => {
    const { transport, user } = open();
    await fillAll(user);
    await user.click(
      screen.getByRole('button', { name: 'Send my application' })
    );
    expect(await screen.findByText('Thank you!')).toBeInTheDocument();
    expect(
      screen.getByText(
        'We got your application. Watch your email for what comes next.'
      )
    ).toBeInTheDocument();
    const input = callsTo(transport, 'Intake.submitApplication')[0]?.input as {
      submission: ApplicationSubmission;
    };
    expect(input).not.toHaveProperty('session');
    expect(input.submission).toEqual(
      expect.objectContaining({
        formSlug: 'volunteer-with-us',
        firstName: 'Eve',
        lastName: 'Park',
        email: 'eve.park@example.org',
        honeypot: null,
        // A41 (RT-38): the stamp getPublicForm gave the page, sent back unchanged.
        formStamp: 'a9XPW00000000012AA.1797230000000.stamp-from-the-server',
      })
    );
    expect(input.submission.answers).toEqual([
      { questionId: 'a9YPW0000000001AAA', value: 'eve.park@example.org' },
      { questionId: 'a9YPW0000000002AAA', value: 'I like people.' },
      { questionId: 'a9YPW0000000003AAA', value: null },
      { questionId: 'a9YPW0000000004AAA', value: 'Saturday' },
    ]);
  });

  it('shows a missing required answer next to the question and keeps the others', async () => {
    const { transport, user } = open();
    await fillAll(user);
    await user.clear(
      screen.getByLabelText('Why do you want to help?', { exact: false })
    );
    await user.click(
      screen.getByRole('button', { name: 'Send my application' })
    );
    expect(
      await screen.findByText('Answer every question marked Required.')
    ).toBeInTheDocument();
    expect(screen.getByLabelText('First name', { exact: false })).toHaveValue(
      'Eve'
    );
    expect(screen.getByLabelText('Saturday')).toBeChecked();
    expect(callsTo(transport, 'Intake.submitApplication')).toHaveLength(0);
  });

  it('checks the email before sending', async () => {
    const { user } = open();
    await fillAll(user);
    await user.clear(screen.getByLabelText('Email', { exact: false }));
    await user.type(
      screen.getByLabelText('Email', { exact: false }),
      'eve.park'
    );
    await user.click(
      screen.getByRole('button', { name: 'Send my application' })
    );
    expect(
      await screen.findByText('Type an email like name@example.org.')
    ).toBeInTheDocument();
  });

  it.each([
    [
      'PW_Error_Rate_Limited',
      'Too many tries. Wait a few minutes, then try again.',
    ],
    [
      'PW_Error_Int_Form_Closed',
      'This form is not taking applications right now.',
    ],
    ['PW_Error_Int_Required_Answer', 'Answer every question marked Required.'],
    [
      'PW_Error_Validation',
      'Something needs a fix. Check the answers marked in red.',
    ],
  ])(
    'shows %s from submitApplication in plain words and keeps the answers',
    async (labelKey, message) => {
      const { user } = open({
        failures: { 'Intake.submitApplication': labelKey },
      });
      await fillAll(user);
      await user.click(
        screen.getByRole('button', { name: 'Send my application' })
      );
      expect(await screen.findByText(message)).toBeInTheDocument();
      expect(screen.getByLabelText('Last name', { exact: false })).toHaveValue(
        'Park'
      );
      expect(document.body.textContent).not.toContain('PW_Error');
    }
  );

  it('says the form is closed when getPublicForm refuses', async () => {
    open({ failures: { 'Intake.getPublicForm': 'PW_Error_Int_Form_Closed' } });
    expect(
      await screen.findByText('This form is not taking applications right now.')
    ).toBeInTheDocument();
  });

  it('works by keyboard alone and axe finds nothing', async () => {
    const { transport, user } = open();
    await screen.findByLabelText('First name', { exact: false });
    await user.tab();
    let guard = 0;
    while (
      document.activeElement !==
        screen.getByLabelText('First name', { exact: false }) &&
      guard++ < 20
    ) {
      await user.tab();
    }
    await user.keyboard('Eve');
    await user.tab();
    await user.keyboard('Park');
    await user.tab();
    await user.keyboard('eve.park@example.org');
    await user.tab();
    await user.tab();
    await user.keyboard('I like people.');
    await expectNoAxeViolations();
    screen.getByRole('button', { name: 'Send my application' }).focus();
    await user.keyboard('{Enter}');
    await waitFor(() =>
      expect(callsTo(transport, 'Intake.submitApplication')).toHaveLength(1)
    );
  });

  it('is a public page', () => {
    expect(route).toEqual(
      expect.objectContaining({ path: 'apply/:slug', access: 'public' })
    );
  });
});

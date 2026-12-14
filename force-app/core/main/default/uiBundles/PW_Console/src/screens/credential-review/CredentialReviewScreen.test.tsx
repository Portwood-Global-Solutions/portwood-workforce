import { fireEvent, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  type CredentialDecision,
  type CredentialView,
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
import { CredentialReviewScreen } from './CredentialReviewScreen';
import {
  expiryProblem,
  isImage,
  PAGE_SIZE,
  resultErrorKey,
  summarize,
} from './credentialReview';

const idOf = (n: number) => `a0PPW${String(n).padStart(13, '0')}`;

function credential(overrides: Partial<CredentialView> = {}): CredentialView {
  return sample('CredentialView', overrides) as CredentialView;
}

const ANA = credential({
  credentialId: idOf(1),
  contactName: 'Ana Ruiz',
  name: 'First Aid Card',
  credentialType: 'Certification',
  issuedOn: '2026-12-01',
  expiresOn: null,
  file: {
    contentVersionId: '068PW0000000000001',
    fileName: 'first-aid.jpg',
    downloadUrl: '/sfc/servlet.shepherd/version/download/068PW0000000000001',
  },
});

const BEN = credential({
  credentialId: idOf(2),
  contactName: 'Ben Cole',
  name: 'Food Handler',
  credentialType: 'License',
  issuedOn: '2026-11-20',
  expiresOn: '2027-11-20',
  file: null,
});

const many = (count: number) =>
  Array.from({ length: count }, (_, i) =>
    credential({
      credentialId: idOf(i + 10),
      contactName: `Person ${String(i + 1).padStart(3, '0')}`,
      name: 'Food Handler',
    })
  );

const savedAll = ({ decision }: { decision: CredentialDecision }) =>
  decision.credentialIds.map((recordId): RecordResult => ({
    recordId,
    success: true,
  }));

function setup(rows: CredentialView[], options: MockTransportOptions = {}) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Training.listCredentialsToVerify': () => rows,
      'Training.decideCredentials': savedAll,
      ...options.handlers,
    },
  });
  const view = renderWithProviders(
    <CredentialReviewScreen client={createConsoleClient(transport)} />,
    { route: '/training/credentials' }
  );
  return { transport, view };
}

const decisions = (transport: ReturnType<typeof createMockTransport>) =>
  transport.calls.filter(call => call.key === 'Training.decideCredentials');

async function openRow(name: string) {
  const user = userEvent.setup();
  await user.click(await screen.findByRole('button', { name }));
  return { user, dialog: await screen.findByRole('dialog') };
}

describe('Credentials to check (TRN-004)', () => {
  it('renders the fixtures through listCredentialsToVerify', async () => {
    const transport = createMockTransport();
    const view = renderWithProviders(
      <CredentialReviewScreen client={createConsoleClient(transport)} />,
      { route: '/training/credentials' }
    );
    expect(await screen.findByText('Sample contact name')).toBeInTheDocument();
    expect(transport.calls[0]?.key).toBe('Training.listCredentialsToVerify');
    expect(screen.getByText('Training')).toBeInTheDocument();
    await expectNoAxeViolations(view.container);
  });

  it('approves a first aid card with an expiry date through decideCredentials', async () => {
    const { transport } = setup([ANA, BEN]);
    const { user, dialog } = await openRow(
      'Check First Aid Card from Ana Ruiz'
    );
    expect(
      within(dialog).getByRole('img', {
        name: 'The file Ana Ruiz sent for First Aid Card',
      })
    ).toHaveAttribute('src', ANA.file?.downloadUrl);
    expect(
      within(dialog).getByRole('link', { name: /Open first-aid.jpg/ })
    ).toHaveAttribute('target', '_blank');
    await expectNoAxeViolations(document.body);
    fireEvent.change(within(dialog).getByLabelText(/Expires on/), {
      target: { value: '2027-12-13' },
    });
    await user.click(within(dialog).getByRole('button', { name: /Approve/ }));
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
    expect(decisions(transport)[0]?.input).toEqual({
      decision: {
        credentialIds: [ANA.credentialId],
        status: 'Valid',
        expiresOn: '2027-12-13',
        note: null,
      },
    });
    expect(screen.queryByText('Ana Ruiz')).toBeNull();
    expect(screen.getByText('Ben Cole')).toBeInTheDocument();
    expect(
      screen.getByText('1 credential approved. It counts for sign-ups now.')
    ).toBeInTheDocument();
  });

  it('needs a reason to reject, and sends nothing without one', async () => {
    const { transport } = setup([ANA, BEN]);
    const { user, dialog } = await openRow('Check Food Handler from Ben Cole');
    expect(
      within(dialog).getByText(en['credentials.review.noFile'])
    ).toBeInTheDocument();
    await user.click(within(dialog).getByRole('button', { name: /Reject/ }));
    const reason = within(dialog).getByLabelText(/Reason/);
    expect(reason).toHaveAttribute('aria-invalid', 'true');
    expect(
      within(dialog).getByText(en['shared.error.validation'])
    ).toBeVisible();
    expect(decisions(transport)).toHaveLength(0);

    await user.type(reason, 'The card is not readable.');
    await user.click(within(dialog).getByRole('button', { name: /Reject/ }));
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
    expect(decisions(transport)[0]?.input).toEqual({
      decision: {
        credentialIds: [BEN.credentialId],
        status: 'Failed',
        expiresOn: null,
        note: 'The card is not readable.',
      },
    });
    expect(
      screen.getByText(
        'Food Handler from Ben Cole was rejected. We sent them your reason.'
      )
    ).toBeInTheDocument();
  });

  it('refuses an expiry date before the issue date on the step', async () => {
    const { transport } = setup([ANA]);
    const { user, dialog } = await openRow(
      'Check First Aid Card from Ana Ruiz'
    );
    fireEvent.change(within(dialog).getByLabelText(/Expires on/), {
      target: { value: '2026-01-01' },
    });
    await user.click(within(dialog).getByRole('button', { name: /Approve/ }));
    expect(within(dialog).getByLabelText(/Expires on/)).toHaveAttribute(
      'aria-invalid',
      'true'
    );
    expect(decisions(transport)).toHaveLength(0);
  });

  it('shows PW_Error_Validation in plain words when decideCredentials fails with it', async () => {
    setup([ANA], {
      failures: { 'Training.decideCredentials': 'PW_Error_Validation' },
    });
    const { user, dialog } = await openRow(
      'Check First Aid Card from Ana Ruiz'
    );
    await user.click(within(dialog).getByRole('button', { name: /Approve/ }));
    expect(await within(dialog).findByRole('alert')).toHaveTextContent(
      en['shared.error.validation']
    );
    expect(screen.getByRole('dialog')).toBeInTheDocument();
  });

  it('keeps the row when a RecordResult says it was not saved', async () => {
    setup([ANA], {
      handlers: {
        'Training.decideCredentials': ({ decision }) => [
          {
            recordId: decision.credentialIds[0],
            success: false,
            errorKey: 'PW_Error_Not_Authorized',
          },
        ],
      },
    });
    const { user, dialog } = await openRow(
      'Check First Aid Card from Ana Ruiz'
    );
    await user.click(within(dialog).getByRole('button', { name: /Approve/ }));
    expect(await within(dialog).findByRole('alert')).toHaveTextContent(
      en['shared.error.notAuthorized']
    );
  });

  it('says to pick fewer when more than 200 are picked, and sends nothing', async () => {
    const user = userEvent.setup();
    const { transport } = setup(many(201));
    await user.click(
      await screen.findByRole('checkbox', { name: 'Pick all 201' })
    );
    expect(screen.getByText('201 picked')).toBeInTheDocument();
    await user.click(
      screen.getByRole('button', { name: /Approve the picked ones/ })
    );
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['shared.error.tooMany']
    );
    expect(decisions(transport)).toHaveLength(0);
    expect(screen.getByText('Page 1 of 9')).toBeInTheDocument();
  });

  it('shows PW_Error_Too_Many in plain words when decideCredentials fails with it', async () => {
    const user = userEvent.setup();
    setup([ANA, BEN], {
      failures: { 'Training.decideCredentials': 'PW_Error_Too_Many' },
    });
    await user.click(
      await screen.findByRole('checkbox', {
        name: 'Pick First Aid Card from Ana Ruiz',
      })
    );
    await user.click(
      screen.getByRole('button', { name: /Approve the picked ones/ })
    );
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['shared.error.tooMany']
    );
    expect(screen.getByText('Ana Ruiz')).toBeInTheDocument();
  });

  it('keeps 200 rows usable: paged in list order and reachable by keyboard', async () => {
    const user = userEvent.setup();
    const { transport } = setup(many(200), {
      handlers: {
        'Training.decideCredentials': ({ decision }) =>
          decision.credentialIds.map((recordId, i) => ({
            recordId,
            success: i > 0,
            errorKey: i > 0 ? null : 'PW_Error_Validation',
          })),
      },
    });
    expect(await screen.findByText('Person 001')).toBeInTheDocument();
    expect(screen.getAllByRole('row')).toHaveLength(PAGE_SIZE + 1);
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    const next = screen.getByRole('button', { name: /Next page/ });
    next.focus();
    await user.keyboard('{Enter}');
    expect(await screen.findByText('Person 026')).toBeInTheDocument();
    expect(screen.getByText('Page 2 of 8')).toBeInTheDocument();

    screen.getByRole('checkbox', { name: 'Pick all 200' }).focus();
    await user.keyboard(' ');
    await user.click(
      screen.getByRole('button', { name: /Approve the picked ones/ })
    );
    expect(
      await screen.findByText(
        `1 credential was not changed: ${en['shared.error.validation']}`
      )
    ).toBeInTheDocument();
    const sent = decisions(transport)[0]?.input as {
      decision: CredentialDecision;
    };
    expect(sent.decision.credentialIds).toHaveLength(200);
    expect(screen.getAllByRole('row')).toHaveLength(2);
    expect(screen.getByText('Person 001')).toBeInTheDocument();
  });

  it('opens a row, and approves it, with the keyboard alone', async () => {
    const user = userEvent.setup();
    const { transport } = setup([BEN]);
    const open = await screen.findByRole('button', {
      name: 'Check Food Handler from Ben Cole',
    });
    open.focus();
    await user.keyboard('{Enter}');
    const dialog = await screen.findByRole('dialog');
    await expectNoAxeViolations(document.body);
    const approve = within(dialog).getByRole('button', { name: /Approve/ });
    for (let tab = 0; tab < 10 && document.activeElement !== approve; tab++) {
      await user.tab();
    }
    expect(approve).toHaveFocus();
    await user.keyboard('{Enter}');
    await waitFor(() => expect(decisions(transport)).toHaveLength(1));
    expect(decisions(transport)[0]?.input).toMatchObject({
      decision: { status: 'Valid', expiresOn: '2027-11-20' },
    });
    expect(await screen.findByText(en['credentials.list.empty'])).toBeVisible();
  });

  it('names a credential sent without a name by its type, never "null"', async () => {
    // The org returns no name when the person left Credential Name empty.
    const unnamed = credential({
      credentialId: idOf(3),
      contactName: 'Maya Greer',
      name: null as unknown as string,
      credentialType: 'Training',
    });
    const blank = credential({
      credentialId: idOf(4),
      contactName: 'Amir Petrov',
      name: '  ',
      credentialType: 'License',
    });
    setup([unnamed, blank]);
    expect(
      await screen.findByRole('button', {
        name: 'Check Training from Maya Greer',
      })
    ).toBeInTheDocument();
    expect(
      screen.getByRole('button', { name: 'Check License from Amir Petrov' })
    ).toBeInTheDocument();
    expect(screen.queryByText(/null/)).not.toBeInTheDocument();
    const { dialog } = await openRow('Check Training from Maya Greer');
    expect(within(dialog).queryByText(/null/)).not.toBeInTheDocument();
  });

  it('offers Try again when listCredentialsToVerify fails', async () => {
    setup([], {
      failures: {
        'Training.listCredentialsToVerify': 'PW_Error_Not_Authorized',
      },
    });
    expect(
      await screen.findByRole('button', { name: /Try again/ })
    ).toBeInTheDocument();
  });

  it('reads results, file kinds, and dates plainly', () => {
    expect(isImage('card.PNG')).toBe(true);
    expect(isImage('card.pdf')).toBe(false);
    expect(isImage(null)).toBe(false);
    expect(resultErrorKey('PW_Error_Too_Many')).toBe('shared.error.tooMany');
    expect(resultErrorKey('PW_Nope')).toBe('shared.error.unexpected');
    expect(resultErrorKey(null)).toBe('shared.error.unexpected');
    expect(
      summarize([
        { recordId: idOf(1), success: true },
        { recordId: null, success: false, errorKey: null },
      ])
    ).toEqual({
      saved: new Set([idOf(1)]),
      firstFailure: 'shared.error.unexpected',
      failedCount: 1,
    });
    expect(expiryProblem(ANA, '')).toBe(false);
    expect(expiryProblem(ANA, '2026-12-01')).toBe(false);
    expect(expiryProblem(BEN, '2026-01-01')).toBe(true);
  });
});

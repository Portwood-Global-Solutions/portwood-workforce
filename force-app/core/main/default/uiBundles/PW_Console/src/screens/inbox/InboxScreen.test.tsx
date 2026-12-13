import { screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  type MessageView,
  type StaffReply,
  type ThreadQuery,
  type ThreadView,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { en } from '@/i18n/generated/catalog';
import { renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import { InboxScreen } from './InboxScreen';
import { afterReply, PAGE_SIZE, withReply } from './inbox';

const contactOf = (n: number) => `003PW${String(n).padStart(13, '0')}`;
const messageOf = (n: number) => `a0PPW${String(n).padStart(13, '0')}`;

function note(
  n: number,
  contact: number,
  direction: MessageView['direction'],
  preview: string,
  sentAt: string
): MessageView {
  return sample('MessageView', {
    messageId: messageOf(n),
    contactId: contactOf(contact),
    direction,
    preview,
    status: direction === 'Inbound' ? 'Received' : 'Sent',
    sentAt,
  }) as MessageView;
}

function thread(
  contact: number,
  name: string,
  unread: number,
  messages: MessageView[]
): ThreadView {
  return sample('ThreadView', {
    contactId: contactOf(contact),
    contactName: name,
    unread,
    messages,
  }) as ThreadView;
}

// listThreads answers newest conversation first, each thread's messages newest first.
const AVA = thread(1, 'Ava Reed', 1, [
  note(1, 1, 'Inbound', 'Can I bring my son?', '2027-03-06T14:00:00.000Z'),
  note(2, 1, 'Outbound', 'Thanks for signing up!', '2027-03-01T15:00:00.000Z'),
]);
const CY = thread(3, 'Cy Lane', 1, [
  note(3, 3, 'Inbound', 'Please call me', '2027-03-05T15:00:00.000Z'),
]);
const BEN = thread(2, 'Ben Ortiz', 0, [
  note(4, 2, 'Inbound', 'See you Saturday', '2027-03-04T15:00:00.000Z'),
]);

const many = (count: number) =>
  Array.from({ length: count }, (_, i) =>
    thread(i + 10, `Person ${String(i + 1).padStart(3, '0')}`, 0, [
      note(i + 10, i + 10, 'Inbound', 'Hello', '2027-03-04T15:00:00.000Z'),
    ])
  );

const replied = ({ reply }: { reply: StaffReply }): MessageView =>
  note(99, 0, 'Outbound', reply.bodyText, '2027-03-06T16:00:00.000Z');

function setup(rows: ThreadView[], options: MockTransportOptions = {}) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Messaging.listThreads': () => rows,
      'Messaging.replyToVolunteer': replied,
      ...options.handlers,
    },
  });
  const view = renderWithProviders(
    <InboxScreen client={createConsoleClient(transport)} />,
    { route: '/inbox' }
  );
  return { transport, view };
}

const callsTo = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

async function openThread(name: string) {
  const user = userEvent.setup();
  await user.click(
    await screen.findByRole('button', {
      name: `Open the messages with ${name}`,
    })
  );
  return {
    user,
    thread: screen.getByRole('region', { name: `Messages with ${name}` }),
  };
}

describe('The inbox (MSG-005)', () => {
  it('renders the fixtures through listThreads', async () => {
    const transport = createMockTransport();
    const view = renderWithProviders(
      <InboxScreen client={createConsoleClient(transport)} />,
      { route: '/inbox' }
    );
    expect(await screen.findByText('Sample contact name')).toBeInTheDocument();
    expect(transport.calls[0]?.key).toBe('Messaging.listThreads');
    expect(screen.getByText('3 new')).toBeInTheDocument();
    await expectNoAxeViolations(view.container);
  });

  it('lists threads newest first, as listThreads answers', async () => {
    setup([AVA, CY, BEN]);
    await screen.findByText('Ava Reed');
    const names = screen
      .getAllByRole('rowheader')
      .map(cell => cell.textContent);
    expect(names).toEqual(['Ava Reed', 'Cy Lane', 'Ben Ortiz']);
    expect(screen.getByText('Can I bring my son?')).toBeInTheDocument();
  });

  it('answers a reply through replyToVolunteer and marks the thread read', async () => {
    const { transport, view } = setup([AVA, CY, BEN]);
    const { user, thread: open } = await openThread('Ava Reed');
    expect(
      within(open).getByRole('heading', { name: 'Messages with Ava Reed' })
    ).toHaveFocus();
    const said = within(open).getAllByRole('listitem');
    expect(said[0]).toHaveTextContent('Thanks for signing up!');
    expect(said[1]).toHaveTextContent('Can I bring my son?');
    await user.type(
      within(open).getByRole('textbox', { name: /Your answer/ }),
      'Yes, if he is 12 or older.'
    );
    await user.click(within(open).getByRole('button', { name: /Send/ }));
    expect(
      await within(open).findByText('Your answer to Ava Reed was sent.')
    ).toBeInTheDocument();
    const sent = callsTo(transport, 'Messaging.replyToVolunteer')[0]?.input as {
      reply: StaffReply;
    };
    expect(sent.reply).toEqual({
      contactId: AVA.contactId,
      inReplyToId: AVA.messages[0]?.messageId,
      bodyText: 'Yes, if he is 12 or older.',
    });
    const after = within(open).getAllByRole('listitem');
    expect(after.at(-1)).toHaveTextContent('Yes, if he is 12 or older.');
    expect(after.at(-1)).toHaveTextContent('We wrote');
    const avaRow = screen.getByRole('rowheader', { name: 'Ava Reed' })
      .parentElement as HTMLElement;
    expect(within(avaRow).getByText('Read')).toBeInTheDocument();
    await expectNoAxeViolations(view.container);
  });

  it('answers an opted-out person like anyone else', async () => {
    const { transport } = setup([AVA, CY, BEN]);
    const { user, thread: open } = await openThread('Cy Lane');
    await user.type(
      within(open).getByRole('textbox', { name: /Your answer/ }),
      'I will call you today.'
    );
    await user.click(within(open).getByRole('button', { name: /Send/ }));
    expect(
      await within(open).findByText('Your answer to Cy Lane was sent.')
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Messaging.replyToVolunteer')).toHaveLength(1);
  });

  it('asks for an answer before sending, and sends nothing', async () => {
    const { transport } = setup([AVA]);
    const { user, thread: open } = await openThread('Ava Reed');
    await user.click(within(open).getByRole('button', { name: /Send/ }));
    expect(within(open).getByText('Type an answer first.')).toBeInTheDocument();
    expect(
      within(open).getByRole('textbox', { name: /Your answer/ })
    ).toHaveAttribute('aria-invalid', 'true');
    expect(callsTo(transport, 'Messaging.replyToVolunteer')).toHaveLength(0);
  });

  it('searches and shows only unread threads through listThreads', async () => {
    const { transport } = setup([AVA, CY, BEN]);
    const user = userEvent.setup();
    await screen.findByText('Ava Reed');
    await user.type(
      screen.getByRole('searchbox', { name: /Find a person or subject/ }),
      ' Ava '
    );
    await user.click(
      screen.getByRole('checkbox', { name: /Only show unread/ })
    );
    await user.click(screen.getByRole('button', { name: 'Find' }));
    await screen.findByText('Ava Reed');
    const queries = callsTo(transport, 'Messaging.listThreads').map(
      call => (call.input as { query: ThreadQuery }).query
    );
    expect(queries[0]).toEqual({
      unreadOnly: false,
      searchText: null,
      limitCount: 200,
    });
    expect(queries.at(-1)).toEqual({
      unreadOnly: true,
      searchText: 'Ava',
      limitCount: 200,
    });
  });

  it('shows PW_Error_Validation in plain words when listThreads fails with it', async () => {
    setup([], { failures: { 'Messaging.listThreads': 'PW_Error_Validation' } });
    expect(
      await screen.findByText(en['shared.error.validation'])
    ).toBeInTheDocument();
    expect(
      screen.getByRole('button', { name: /Try again/ })
    ).toBeInTheDocument();
  });

  it('shows PW_Error_Msg_Daily_Limit in plain words when replyToVolunteer fails with it', async () => {
    setup([AVA], {
      failures: { 'Messaging.replyToVolunteer': 'PW_Error_Msg_Daily_Limit' },
    });
    const { user, thread: open } = await openThread('Ava Reed');
    await user.type(
      within(open).getByRole('textbox', { name: /Your answer/ }),
      'Yes.'
    );
    await user.click(within(open).getByRole('button', { name: /Send/ }));
    expect(await within(open).findByRole('alert')).toHaveTextContent(
      en['messaging.error.dailyLimit']
    );
    expect(
      within(open).getByRole('textbox', { name: /Your answer/ })
    ).toHaveValue('Yes.');
  });

  it('keeps 200 threads usable: paged in list order and reachable by keyboard', async () => {
    const user = userEvent.setup();
    const { transport } = setup(many(200));
    expect(await screen.findByText('Person 001')).toBeInTheDocument();
    expect(screen.getAllByRole('row')).toHaveLength(PAGE_SIZE + 1);
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    screen.getByRole('button', { name: /Next page/ }).focus();
    await user.keyboard('{Enter}');
    expect(await screen.findByText('Person 026')).toBeInTheDocument();
    expect(screen.getByText('Page 2 of 8')).toBeInTheDocument();

    screen
      .getByRole('button', { name: 'Open the messages with Person 026' })
      .focus();
    await user.keyboard('{Enter}');
    const heading = screen.getByRole('heading', {
      name: 'Messages with Person 026',
    });
    expect(heading).toHaveFocus();
    await user.tab();
    await user.keyboard('Thank you!');
    await user.tab();
    expect(screen.getByRole('button', { name: /Send/ })).toHaveFocus();
    await user.keyboard('{Enter}');
    expect(
      await screen.findByText('Your answer to Person 026 was sent.')
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Messaging.replyToVolunteer')).toHaveLength(1);
    expect(screen.getAllByRole('rowheader')[0]).toHaveTextContent('Person 026');
  });
});

describe('inbox helpers', () => {
  it('puts a reply newest, clears unread, and moves the thread to the top', () => {
    const reply = replied({
      reply: { contactId: CY.contactId, bodyText: 'Hi', inReplyToId: null },
    });
    const answered = withReply(CY, reply);
    expect(answered.unread).toBe(0);
    expect(answered.messages[0]).toBe(reply);
    expect(
      afterReply([AVA, CY, BEN], answered).map(t => t.contactName)
    ).toEqual(['Cy Lane', 'Ava Reed', 'Ben Ortiz']);
  });
});

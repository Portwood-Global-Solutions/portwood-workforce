import type { MessageView, ThreadView } from '@/api/generated';

export const INBOX_HELP = 'answer-volunteer-replies';
/** Conversations per page: one screen of rows. */
export const PAGE_SIZE = 25;
/** listThreads answers at most 200 conversations (ThreadQuery.limitCount). */
export const MAX_THREADS = 200;
/** ThreadQuery.searchText holds at most 80 characters. */
export const SEARCH_MAX = 80;
/** StaffReply.bodyText holds at most 32768 characters. */
export const REPLY_MAX = 32768;

export function pageCount(total: number): number {
  return Math.max(1, Math.ceil(total / PAGE_SIZE));
}

/** The rows on one page, counting pages from 0. */
export function pageOf<T>(rows: T[], page: number): T[] {
  return rows.slice(page * PAGE_SIZE, (page + 1) * PAGE_SIZE);
}

/** The thread's newest message: listThreads gives each thread's messages newest first. */
export function latestOf(thread: ThreadView): MessageView | undefined {
  return thread.messages[0];
}

/** The thread's messages oldest first, as a conversation reads. */
export function oldestFirst(thread: ThreadView): MessageView[] {
  return [...thread.messages].reverse();
}

/** The thread after a reply: the reply is newest, and nothing is unread any more. */
export function withReply(thread: ThreadView, reply: MessageView): ThreadView {
  return { ...thread, unread: 0, messages: [reply, ...thread.messages] };
}

/** The list after a reply: the answered thread moves to the top, as it is now the newest. */
export function afterReply(
  threads: ThreadView[],
  answered: ThreadView
): ThreadView[] {
  return [
    answered,
    ...threads.filter(thread => thread.contactId !== answered.contactId),
  ];
}

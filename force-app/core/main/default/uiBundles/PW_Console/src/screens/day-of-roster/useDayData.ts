import { useCallback, useEffect, useState } from 'react';
import type {
  AssignmentView,
  ConsoleClient,
  RosterActionResult,
  ShiftView,
} from '@/api/generated';
import type { TableState } from '@/ui';
import { rosterRows, sortShifts } from './dayOfRoster';

export interface Loaded<T> {
  data: T;
  state: TableState;
  reload: () => void;
}

/** What one load answered, and for which request, so a stale answer reads as loading. */
interface Answer<T> {
  key: string;
  data: T;
  state: TableState;
}

const NO_SHIFTS: ShiftView[] = [];
const NOBODY: AssignmentView[] = [];

function read<T>(answer: Answer<T> | null, key: string, empty: T) {
  const current = answer?.key === key ? answer : null;
  return {
    data: current?.data ?? empty,
    state: current?.state ?? ('loading' as TableState),
  };
}

/** The shifts on one day, earliest first. */
export function useShifts(
  client: ConsoleClient,
  day: string
): Loaded<ShiftView[]> {
  const [attempt, setAttempt] = useState(0);
  const key = `${day}#${attempt}`;
  const [answer, setAnswer] = useState<Answer<ShiftView[]> | null>(null);

  useEffect(() => {
    let active = true;
    client.shiftGeneration
      .listCalendar({
        query: {
          range: { startDate: day, endDate: day },
          programIds: [],
          locationIds: [],
        },
      })
      .then(
        found =>
          active && setAnswer({ key, data: sortShifts(found), state: 'ready' }),
        () => active && setAnswer({ key, data: NO_SHIFTS, state: 'error' })
      );
    return () => {
      active = false;
    };
  }, [client, day, key]);

  const reload = useCallback(() => setAttempt(n => n + 1), []);
  return { ...read(answer, key, NO_SHIFTS), reload };
}

export interface Roster extends Loaded<AssignmentView[]> {
  /** Puts a saved roster button's answer on its row, without a reload. */
  apply: (result: RosterActionResult) => void;
}

/** The people on one shift, by name. Empty while no shift is picked. */
export function useRoster(client: ConsoleClient, shiftId: string): Roster {
  const [attempt, setAttempt] = useState(0);
  const key = `${shiftId}#${attempt}`;
  const [answer, setAnswer] = useState<Answer<AssignmentView[]> | null>(null);

  useEffect(() => {
    if (!shiftId) return;
    let active = true;
    client.assignment.listShiftRoster({ shiftId }).then(
      found =>
        active && setAnswer({ key, data: rosterRows(found), state: 'ready' }),
      () => active && setAnswer({ key, data: NOBODY, state: 'error' })
    );
    return () => {
      active = false;
    };
  }, [client, shiftId, key]);

  const reload = useCallback(() => setAttempt(n => n + 1), []);
  const apply = useCallback((result: RosterActionResult) => {
    setAnswer(current =>
      current
        ? {
            ...current,
            data: current.data.map(row =>
              row.assignmentId === result.assignmentId
                ? {
                    ...row,
                    status: result.status,
                    hours: result.hours,
                    checkedInAt: result.checkedInAt,
                    checkedOutAt: result.checkedOutAt,
                  }
                : row
            ),
          }
        : current
    );
  }, []);
  return { ...read(answer, key, NOBODY), reload, apply };
}

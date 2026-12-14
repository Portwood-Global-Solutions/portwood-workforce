import type { AssignmentView, ConsoleClient, ShiftView } from '@/api/generated';
import type { WizardDefinition } from '@/wizard';
import {
  cameField,
  closeOutRequest,
  CLOSE_OUT_WIZARD_ID,
  HELP_SLUG,
  notCheckedIn,
  type CloseOutAnswers,
} from './dayOfRoster';

export interface CloseOutWizardOptions {
  client: ConsoleClient;
  shift: ShiftView;
  /** The shift's day, `YYYY-MM-DD`, kept with a draft so it opens again. */
  day: string;
  rows: AssignmentView[];
  /** Shows why Close out failed; the wizard stays open to try again. */
  onError: (error: unknown) => void;
  onBack: () => void;
}

/** Close out: who else came, a note for the thank-you email, then review. */
export function createCloseOutWizard({
  client,
  shift,
  day,
  rows,
  onError,
  onBack,
}: CloseOutWizardOptions): WizardDefinition<CloseOutAnswers> {
  const expected = notCheckedIn(rows);
  return {
    id: CLOSE_OUT_WIZARD_ID,
    titleKey: 'dayOfRoster.closeOut.title',
    steps: [
      {
        id: 'came',
        nameKey: 'dayOfRoster.closeOut.came.name',
        questionKey: 'dayOfRoster.closeOut.came.question',
        hintKey: 'dayOfRoster.closeOut.came.hint',
        fields: expected.map(row => ({
          kind: 'checkbox' as const,
          name: cameField(row.assignmentId),
          label: row.contactName,
        })),
        skip: () => expected.length === 0,
        helpSlug: HELP_SLUG,
        helpStep: 5,
      },
      {
        id: 'note',
        nameKey: 'dayOfRoster.closeOut.note.name',
        questionKey: 'dayOfRoster.closeOut.note.question',
        hintKey: 'dayOfRoster.closeOut.note.hint',
        fields: [
          {
            kind: 'textarea',
            name: 'note',
            labelKey: 'dayOfRoster.closeOut.note.field',
            maxLength: 2000,
            rows: 4,
          },
        ],
        // Kept with a draft, so Home opens the close-out for the same shift.
        defaults: () => ({ shiftId: shift.shiftId, day }),
        helpSlug: HELP_SLUG,
        helpStep: 6,
      },
    ],
    review: {
      helpSlug: HELP_SLUG,
      helpStep: 7,
      sentences: answers => {
        const request = closeOutRequest(shift.shiftId, rows, answers);
        const sentences = [
          {
            pluralKey: 'dayOfRoster.closeOut.review.came' as const,
            count: request.attendedAssignmentIds.length,
            stepId: expected.length ? 'came' : undefined,
          },
          {
            pluralKey: 'dayOfRoster.closeOut.review.missed' as const,
            count: request.noShowAssignmentIds.length,
            stepId: expected.length ? 'came' : undefined,
          },
        ];
        return request.thankYouNote
          ? [
              ...sentences,
              {
                key: 'dayOfRoster.closeOut.review.note' as const,
                params: { note: request.thankYouNote },
                stepId: 'note',
              },
            ]
          : sentences;
      },
    },
    draftTitle: () => shift.roleName,
    publish: async answers => {
      try {
        const result = await client.hours.closeOutShift({
          request: closeOutRequest(shift.shiftId, rows, answers),
        });
        return {
          message: {
            key: 'dayOfRoster.closeOut.done',
            params: {
              completed: result.completed,
              noShows: result.noShows,
              hours: result.hoursRecorded,
              thanks: result.thankYousQueued,
            },
          },
          recordId: result.shiftId,
        };
      } catch (error) {
        onError(error);
        throw error;
      }
    },
    whatsNext: () => [
      {
        id: 'back',
        labelKey: 'dayOfRoster.closeOut.back',
        icon: 'back',
        onSelect: onBack,
      },
    ],
  };
}

import type { ConsoleScreenRoute } from '@/console/navigation';
import { ApplicationDetailScreen } from './ApplicationDetailScreen';
import { DECIDE_WIZARD_ID } from './decideWizard';
import { PAPER_WIZARD_ID } from './paperWizard';
import { ReviewQueueScreen } from './ReviewQueueScreen';
import { DecideScreen, PaperScreen } from './WizardPages';

/** The review queue at #/applications (People menu), one application, and its two wizards. */
export const routes: ConsoleScreenRoute[] = [
  {
    path: 'applications',
    element: <ReviewQueueScreen />,
    menu: {
      section: 'people',
      labelKey: 'review.queue.title',
      icon: 'inbox',
      order: 10,
    },
  },
  {
    path: 'applications/decide',
    element: <DecideScreen />,
    wizardIds: [DECIDE_WIZARD_ID],
  },
  {
    path: 'applications/paper',
    element: <PaperScreen />,
    wizardIds: [PAPER_WIZARD_ID],
  },
  { path: 'applications/:applicationId', element: <ApplicationDetailScreen /> },
];

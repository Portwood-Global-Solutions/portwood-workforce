import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { PayoutBatchScreen } from './PayoutBatchScreen';
import { PayoutWizardScreen } from './PayoutWizardScreen';
import { PAYOUT_WIZARD_ID, STIPENDS_HELP } from './stipends';
import { StipendsScreen } from './StipendsScreen';

function Claims() {
  return <StipendsScreen client={useConsoleClient()} />;
}

function Payout() {
  return <PayoutWizardScreen client={useConsoleClient()} />;
}

function Batch() {
  return <PayoutBatchScreen client={useConsoleClient()} />;
}

/** Stipends and expenses (#/stipends), Build a payout, and a payout batch, card PRV-007. */
export const routes: ConsoleScreenRoute[] = [
  {
    path: 'stipends',
    help: STIPENDS_HELP,
    element: <Claims />,
    menu: {
      section: 'setup',
      labelKey: 'stipendsScreen.menu',
      icon: 'check',
      order: 45,
    },
  },
  {
    path: 'stipends/payout',
    help: STIPENDS_HELP,
    element: <Payout />,
    wizardIds: [PAYOUT_WIZARD_ID],
  },
  { path: 'stipends/batch/:batchId', help: STIPENDS_HELP, element: <Batch /> },
];

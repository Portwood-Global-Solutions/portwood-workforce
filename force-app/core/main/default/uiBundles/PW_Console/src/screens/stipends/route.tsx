import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { PayoutBatchesScreen } from './PayoutBatchesScreen';
import { PayoutBatchScreen } from './PayoutBatchScreen';
import { PayoutWizardScreen } from './PayoutWizardScreen';
import { APPROVE_HELP } from './approveHelp';
import { PAYOUT_WIZARD_ID, STIPENDS_HELP } from './stipends';
import { StipendsScreen } from './StipendsScreen';

function Claims() {
  return <StipendsScreen client={useConsoleClient()} />;
}

function Payout() {
  return <PayoutWizardScreen client={useConsoleClient()} />;
}

function Batches() {
  return <PayoutBatchesScreen client={useConsoleClient()} />;
}

function Batch() {
  return <PayoutBatchScreen client={useConsoleClient()} />;
}

/** Stipends and expenses (#/stipends), Build a payout, and a payout batch (PRV-007); the batch list and Approve (PRV-018). */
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
  { path: 'stipends/batches', help: APPROVE_HELP, element: <Batches /> },
  { path: 'stipends/batch/:batchId', help: APPROVE_HELP, element: <Batch /> },
];

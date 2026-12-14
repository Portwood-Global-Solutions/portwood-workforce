import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { CredentialReviewScreen } from './CredentialReviewScreen';

function Credentials() {
  return <CredentialReviewScreen client={useConsoleClient()} />;
}

/** Credentials to check (#/training/credentials), card TRN-004. */
export const route: ConsoleScreenRoute = {
  path: 'training/credentials',
  help: 'check-uploaded-credentials',
  element: <Credentials />,
  menu: {
    section: 'people',
    labelKey: 'credentials.menu',
    icon: 'check',
    order: 62,
  },
};

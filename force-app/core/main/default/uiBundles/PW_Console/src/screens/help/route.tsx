import type { ConsoleScreenRoute } from '@/console/navigation';
import { HelpArticleScreen, HelpIndexScreen } from './HelpPages';

/** In-app help (DES-003): every article at #/help, one at #/help/<slug>. Not in the menu. */
export const routes: ConsoleScreenRoute[] = [
  {
    path: 'help',
    element: <HelpIndexScreen />,
    help: 'find-your-way-around-the-console',
  },
  {
    path: 'help/:slug',
    element: <HelpArticleScreen />,
    help: 'find-your-way-around-the-console',
  },
];

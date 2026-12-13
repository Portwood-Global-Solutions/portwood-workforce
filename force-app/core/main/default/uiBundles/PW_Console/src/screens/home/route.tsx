import type { ConsoleScreenRoute } from '@/console/navigation';
import { HOME_HELP, HomeScreen } from './HomeScreen';

/** The to-do list, at #/home. Not in the menu: the shell's Home shows the same card. */
export const route: ConsoleScreenRoute = {
  path: 'home',
  element: <HomeScreen />,
  help: HOME_HELP,
};

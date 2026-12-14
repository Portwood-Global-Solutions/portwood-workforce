import type { ConsoleScreenRoute } from '@/console/navigation';
import { SwapsCoverageScreen } from './SwapsCoverageScreen';

/** Swaps and cover, at #/swaps, in the Shifts menu. */
export const route: ConsoleScreenRoute = {
  path: 'swaps',
  help: 'approve-swaps-and-find-cover',
  element: <SwapsCoverageScreen />,
  menu: {
    section: 'shifts',
    labelKey: 'swaps.coverage.title',
    icon: 'repeat',
    order: 40,
  },
};

import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { ChaptersScreen } from './ChaptersScreen';
import { ChapterWizardScreen } from './ChapterWizardScreen';
import { CHAPTER_WIZARD_ID, CHAPTERS_HELP } from './chapterWizard';

function Chapters() {
  return <ChaptersScreen client={useConsoleClient()} />;
}

function NewChapter() {
  return <ChapterWizardScreen client={useConsoleClient()} />;
}

/** Chapters (#/chapters) and New chapter (#/chapters/new), card CHP-002. */
export const routes: ConsoleScreenRoute[] = [
  {
    path: 'chapters',
    help: CHAPTERS_HELP,
    element: <Chapters />,
    menu: {
      section: 'people',
      labelKey: 'chapters.menu',
      icon: 'place',
      order: 70,
    },
  },
  {
    path: 'chapters/new',
    help: CHAPTERS_HELP,
    element: <NewChapter />,
    wizardIds: [CHAPTER_WIZARD_ID],
  },
];

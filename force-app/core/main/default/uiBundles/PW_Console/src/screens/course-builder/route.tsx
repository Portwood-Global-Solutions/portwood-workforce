import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { CoursesScreen } from './CoursesScreen';
import { CourseWizardScreen } from './CourseWizardScreen';
import { COURSE_WIZARD_ID } from './courseWizard';

function Courses() {
  return <CoursesScreen client={useConsoleClient()} />;
}

function NewCourse() {
  return <CourseWizardScreen client={useConsoleClient()} />;
}

/** Training (#/training) and New course (#/training/new), card TRN-003. */
export const routes: ConsoleScreenRoute[] = [
  {
    path: 'training',
    help: 'build-a-training-course',
    element: <Courses />,
    menu: {
      section: 'people',
      labelKey: 'courses.menu.list',
      icon: 'list',
      order: 60,
    },
  },
  {
    path: 'training/new',
    help: 'build-a-training-course',
    element: <NewCourse />,
    menu: {
      section: 'people',
      labelKey: 'courses.menu.new',
      icon: 'add',
      order: 61,
    },
    wizardIds: [COURSE_WIZARD_ID],
  },
];

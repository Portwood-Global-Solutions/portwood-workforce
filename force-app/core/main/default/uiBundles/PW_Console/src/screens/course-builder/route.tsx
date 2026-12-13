import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { useParams } from 'react-router';
import { CourseRosterScreen } from './CourseRosterScreen';
import { CoursesScreen } from './CoursesScreen';
import { CourseWizardScreen } from './CourseWizardScreen';
import { COURSE_WIZARD_ID } from './courseWizard';

function Courses() {
  return <CoursesScreen client={useConsoleClient()} />;
}

function CoursePage() {
  const { courseId = '' } = useParams();
  return <CourseRosterScreen client={useConsoleClient()} courseId={courseId} />;
}

function NewCourse() {
  return <CourseWizardScreen client={useConsoleClient()} />;
}

/**
 * Training (#/training) and New course (#/training/new), card TRN-003, and a
 * course page with its roster (#/training/courses/:courseId), card TRN-008.
 */
export const routes: ConsoleScreenRoute[] = [
  {
    path: 'training',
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
    element: <NewCourse />,
    menu: {
      section: 'people',
      labelKey: 'courses.menu.new',
      icon: 'add',
      order: 61,
    },
    wizardIds: [COURSE_WIZARD_ID],
  },
  {
    path: 'training/courses/:courseId',
    element: <CoursePage />,
  },
];

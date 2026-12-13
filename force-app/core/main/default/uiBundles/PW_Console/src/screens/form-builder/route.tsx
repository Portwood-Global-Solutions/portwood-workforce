import type { ConsoleScreenRoute } from '@/console/navigation';
import { FORM_BUILDER_ID } from './formBuilderWizard';
import { FormBuilderScreen } from './FormBuilderScreen';
import { FormsListScreen } from './FormsListScreen';

/** Sign-up forms at #/forms (People menu) and the builder at #/forms/new. */
export const routes: ConsoleScreenRoute[] = [
  {
    path: 'forms',
    element: <FormsListScreen />,
    menu: {
      section: 'people',
      labelKey: 'forms.list.title',
      icon: 'list',
      order: 20,
    },
  },
  {
    path: 'forms/new',
    element: <FormBuilderScreen />,
    wizardIds: [FORM_BUILDER_ID],
  },
];

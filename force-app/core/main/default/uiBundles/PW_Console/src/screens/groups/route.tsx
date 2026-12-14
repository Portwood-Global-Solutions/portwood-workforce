import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { GroupScreen } from './GroupScreen';
import { GroupsScreen } from './GroupsScreen';
import { NewGroupScreen } from './NewGroupScreen';
import { GROUPS_HELP, NEW_GROUP_WIZARD_ID } from './groups';

function Groups() {
  return <GroupsScreen client={useConsoleClient()} />;
}

function NewGroup() {
  return <NewGroupScreen client={useConsoleClient()} />;
}

function Group() {
  return <GroupScreen client={useConsoleClient()} />;
}

/** Groups, New group, and one group, card GRP-004. */
export const routes: ConsoleScreenRoute[] = [
  {
    path: 'groups',
    help: GROUPS_HELP,
    element: <Groups />,
    menu: {
      section: 'people',
      labelKey: 'groups.menu',
      icon: 'people',
      order: 50,
    },
  },
  {
    path: 'groups/new',
    help: GROUPS_HELP,
    element: <NewGroup />,
    wizardIds: [NEW_GROUP_WIZARD_ID],
  },
  {
    path: 'groups/view',
    help: GROUPS_HELP,
    element: <Group />,
  },
];

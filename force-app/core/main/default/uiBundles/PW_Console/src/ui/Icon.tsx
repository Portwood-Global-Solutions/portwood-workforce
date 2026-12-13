import {
  ArrowDown,
  ArrowLeft,
  ArrowRight,
  ArrowUp,
  BookOpen,
  CalendarDays,
  ChartColumn,
  Check,
  ChevronRight,
  CircleAlert,
  CircleCheck,
  CircleHelp,
  Clock,
  FilePen,
  FileSignature,
  House,
  Inbox,
  Info,
  Link,
  ListChecks,
  LoaderCircle,
  MapPin,
  Menu,
  MessageSquare,
  OctagonX,
  PartyPopper,
  Plus,
  RefreshCw,
  Repeat,
  Send,
  Settings,
  Share2,
  Ticket,
  TriangleAlert,
  Upload,
  UserPlus,
  Users,
  X,
} from 'lucide-react';

/** The Portwood icon set. Icons are bundled; none load from a CDN. */
export const ICONS = {
  next: ArrowRight,
  back: ArrowLeft,
  publish: Send,
  stop: OctagonX,
  help: CircleHelp,
  article: BookOpen,
  close: X,
  success: CircleCheck,
  warning: TriangleAlert,
  danger: CircleAlert,
  info: Info,
  check: Check,
  calendar: CalendarDays,
  clock: Clock,
  people: Users,
  place: MapPin,
  repeat: Repeat,
  home: House,
  add: Plus,
  upload: Upload,
  retry: RefreshCw,
  share: Share2,
  link: Link,
  waiver: FileSignature,
  invite: UserPlus,
  loading: LoaderCircle,
  chevron: ChevronRight,
  draft: FilePen,
  inbox: Inbox,
  list: ListChecks,
  celebrate: PartyPopper,
  up: ArrowUp,
  down: ArrowDown,
  menu: Menu,
  message: MessageSquare,
  settings: Settings,
  ticket: Ticket,
  chart: ChartColumn,
} as const;

export type IconName = keyof typeof ICONS;

export interface IconProps {
  name: IconName;
  size?: 'sm' | 'md' | 'lg';
  className?: string;
}

/** A decorative icon. Words beside it always carry the meaning. */
export function Icon({ name, size = 'md', className }: IconProps) {
  const Glyph = ICONS[name];
  const classes = [
    'pw-icon',
    `pw-icon--${size}`,
    name === 'loading' ? 'pw-icon--spin' : '',
    className ?? '',
  ]
    .filter(Boolean)
    .join(' ');
  return (
    <Glyph
      aria-hidden="true"
      focusable="false"
      className={classes}
      data-pw-icon={name}
    />
  );
}

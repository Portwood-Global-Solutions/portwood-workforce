import type { PortalPageRoute } from '@/portal/navigation';
import { ConfirmEmailScreen } from './ConfirmEmailScreen';
import { CONFIRM_EMAIL_PATH, takeConfirmKey } from './confirmEmail';

// An email change link ({site}/confirm-email#link=<key>) carries its key in
// the hash. Take it as the portal loads (the portal reads every route.tsx
// before routes.tsx runs), so the key leaves the address bar at once.
takeConfirmKey();

/** Confirm email (#/confirm-email), card IDN-008. Opened from an email, so anyone may open it. */
export const route: PortalPageRoute = {
  path: CONFIRM_EMAIL_PATH,
  access: 'public',
  element: <ConfirmEmailScreen />,
};

import { useRef, type ReactNode } from 'react';
import { Dialog as Primitive } from 'radix-ui';
import { useI18n } from '@/i18n';
import { Button } from './Button';

export interface DialogProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  title: string;
  description?: string;
  children?: ReactNode;
  /** The dialog's buttons, such as a blue go button. Close is always there too. */
  actions?: ReactNode;
}

/**
 * A modal dialog (Radix, bundled). Focus moves in and stays inside, Escape
 * closes it, and focus returns to the button that opened it.
 */
export function Dialog({
  open,
  onOpenChange,
  title,
  description,
  children,
  actions,
}: DialogProps) {
  const { t } = useI18n();
  // Put focus back where it was when the dialog closes, even without a trigger.
  const returnFocus = useRef<HTMLElement | null>(null);
  return (
    <Primitive.Root open={open} onOpenChange={onOpenChange}>
      <Primitive.Portal>
        <Primitive.Overlay className="pw-dialog__overlay" />
        <Primitive.Content
          className="pw-dialog"
          {...(description ? {} : { 'aria-describedby': undefined })}
          onOpenAutoFocus={() => {
            const active = document.activeElement;
            returnFocus.current = active instanceof HTMLElement ? active : null;
          }}
          onCloseAutoFocus={event => {
            if (!returnFocus.current?.isConnected) return;
            event.preventDefault();
            returnFocus.current.focus();
          }}
        >
          <Primitive.Title className="pw-dialog__title">
            {title}
          </Primitive.Title>
          {description && (
            <Primitive.Description className="pw-dialog__description">
              {description}
            </Primitive.Description>
          )}
          {children && <div className="pw-dialog__body">{children}</div>}
          <div className="pw-dialog__actions">
            <Primitive.Close asChild>
              <Button icon="close" label={t('common.action.close')} />
            </Primitive.Close>
            {actions}
          </div>
        </Primitive.Content>
      </Primitive.Portal>
    </Primitive.Root>
  );
}

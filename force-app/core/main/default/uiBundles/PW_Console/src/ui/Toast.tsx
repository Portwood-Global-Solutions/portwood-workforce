import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
  type ReactNode,
} from 'react';
import { useI18n } from '@/i18n';
import { Button } from './Button';
import { cx } from './cx';
import { Icon } from './Icon';
import type { StatusTone } from './StatusBadge';

export interface ToastInput {
  tone: StatusTone;
  message: string;
  /** Milliseconds before it goes away; 0 keeps it until dismissed. Danger toasts stay by default. */
  duration?: number;
}

interface ToastItem extends Required<ToastInput> {
  id: number;
}

export interface ToastApi {
  show: (toast: ToastInput) => number;
  dismiss: (id: number) => void;
}

const ToastContext = createContext<ToastApi | null>(null);

const DEFAULT_DURATION = 8000;

function ToastCard({
  toast,
  onDismiss,
}: {
  toast: ToastItem;
  onDismiss: (id: number) => void;
}) {
  const { t } = useI18n();
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);

  const stop = useCallback(() => {
    if (timer.current) clearTimeout(timer.current);
    timer.current = null;
  }, []);
  const start = useCallback(() => {
    stop();
    if (toast.duration > 0)
      timer.current = setTimeout(() => onDismiss(toast.id), toast.duration);
  }, [onDismiss, stop, toast.duration, toast.id]);

  const card = useRef<HTMLDivElement>(null);

  // The timer pauses while the pointer or focus is on the message, which gives
  // people time to read it (WCAG 2.2.1). The card itself is not a control.
  useEffect(() => {
    const node = card.current;
    start();
    if (!node) return stop;
    const pauseOn = ['mouseenter', 'focusin'] as const;
    const resumeOn = ['mouseleave', 'focusout'] as const;
    pauseOn.forEach(type => node.addEventListener(type, stop));
    resumeOn.forEach(type => node.addEventListener(type, start));
    return () => {
      stop();
      pauseOn.forEach(type => node.removeEventListener(type, stop));
      resumeOn.forEach(type => node.removeEventListener(type, start));
    };
  }, [start, stop]);

  return (
    <div ref={card} className={cx('pw-toast', `pw-toast--${toast.tone}`)}>
      <Icon name={toast.tone} />
      <p className="pw-toast__message">{toast.message}</p>
      <Button
        icon="close"
        label={t('common.action.dismiss')}
        onClick={() => onDismiss(toast.id)}
      />
    </div>
  );
}

/** Holds short messages. Polite ones wait for the screen reader; danger ones interrupt. */
export function ToastProvider({ children }: { children: ReactNode }) {
  const { t } = useI18n();
  const [toasts, setToasts] = useState<ToastItem[]>([]);
  const nextId = useRef(1);

  const dismiss = useCallback((id: number) => {
    setToasts(current => current.filter(toast => toast.id !== id));
  }, []);

  const show = useCallback((input: ToastInput) => {
    const id = nextId.current++;
    const duration =
      input.duration ?? (input.tone === 'danger' ? 0 : DEFAULT_DURATION);
    setToasts(current => [...current, { ...input, duration, id }]);
    return id;
  }, []);

  const api = useMemo(() => ({ show, dismiss }), [show, dismiss]);
  const polite = toasts.filter(toast => toast.tone !== 'danger');
  const urgent = toasts.filter(toast => toast.tone === 'danger');

  return (
    <ToastContext.Provider value={api}>
      {children}
      <section className="pw-toasts" aria-label={t('common.toast.region')}>
        <div aria-live="polite" aria-relevant="additions text">
          {polite.map(toast => (
            <ToastCard key={toast.id} toast={toast} onDismiss={dismiss} />
          ))}
        </div>
        <div aria-live="assertive" aria-relevant="additions text">
          {urgent.map(toast => (
            <ToastCard key={toast.id} toast={toast} onDismiss={dismiss} />
          ))}
        </div>
      </section>
    </ToastContext.Provider>
  );
}

export function useToast(): ToastApi {
  const api = useContext(ToastContext);
  if (!api) throw new Error('useToast needs a ToastProvider above it.');
  return api;
}

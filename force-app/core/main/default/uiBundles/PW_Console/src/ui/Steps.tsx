import { useI18n } from '@/i18n';
import { cx } from './cx';
import { Icon } from './Icon';
import { VisuallyHidden } from './VisuallyHidden';

export interface StepsItem {
  id: string;
  label: string;
}

export interface StepsProps {
  steps: StepsItem[];
  currentIndex: number;
  className?: string;
}

/** "Step 2 of 6" and the list of steps, with the current one marked for screen readers. */
export function Steps({ steps, currentIndex, className }: StepsProps) {
  const { t } = useI18n();
  return (
    <nav
      className={cx('pw-steps', className)}
      aria-label={t('common.wizard.progress')}
    >
      <p className="pw-steps__count">
        {t('common.wizard.stepOf', {
          current: currentIndex + 1,
          total: steps.length,
        })}
      </p>
      <ol className="pw-steps__list">
        {steps.map((step, index) => {
          const state =
            index < currentIndex
              ? 'done'
              : index === currentIndex
                ? 'current'
                : 'todo';
          const stateWord =
            state === 'done'
              ? t('common.wizard.stepDone', { name: step.label })
              : state === 'current'
                ? t('common.wizard.stepCurrent', { name: step.label })
                : t('common.wizard.stepTodo', { name: step.label });
          return (
            <li
              key={step.id}
              className={cx('pw-steps__item', `pw-steps__item--${state}`)}
              aria-current={state === 'current' ? 'step' : undefined}
              data-state={state}
            >
              <span className="pw-steps__marker" aria-hidden="true">
                {state === 'done' ? <Icon name="check" size="sm" /> : index + 1}
              </span>
              <span className="pw-steps__label" aria-hidden="true">
                {step.label}
              </span>
              <VisuallyHidden>{stateWord}</VisuallyHidden>
            </li>
          );
        })}
      </ol>
    </nav>
  );
}

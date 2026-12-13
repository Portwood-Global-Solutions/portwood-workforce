import { useI18n } from '@/i18n';
import { LinkButton } from '../Button';
import { useHelp } from './HelpProvider';

export interface HelpLinkProps {
  /** The how-to article, by its slug in docs/how-to. */
  slug: string;
  /** The article step that matches the screen, if known. */
  step?: number;
  label?: string;
}

/** Opens the how-to article for the current step in the help panel. */
export function HelpLink({ slug, step, label }: HelpLinkProps) {
  const { t } = useI18n();
  const help = useHelp();
  const showing =
    help.request !== null &&
    'target' in help.request &&
    help.request.target.slug === slug;
  return (
    <LinkButton
      className="pw-help-link"
      icon="article"
      label={label ?? t('common.help.link')}
      action="help"
      aria-expanded={showing}
      data-help-slug={slug}
      onClick={() => help.open({ slug, step })}
    />
  );
}

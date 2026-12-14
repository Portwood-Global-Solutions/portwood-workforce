import { useEffect, useState } from 'react';
import type { ConsoleClient, EmbedKind } from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import { Button, Icon, Notice, RadioCards } from '@/ui';
import { settingsErrorKey } from './settingsWizard';

type Snippet =
  { kind: EmbedKind; code: string } | { kind: EmbedKind; error: MessageKey };

/**
 * Website sign-up: pick a frame or a script, see the code buildEmbedSnippet
 * writes, and copy it. Before the portal exists it says what to do instead.
 */
export function EmbedStep({ client }: { client: ConsoleClient }) {
  const { t } = useI18n();
  const [kind, setKind] = useState<EmbedKind>('Frame');
  const [snippet, setSnippet] = useState<Snippet | null>(null);
  const [copied, setCopied] = useState(false);

  useEffect(() => {
    let active = true;
    client.setup
      .buildEmbedSnippet({ kind })
      .then(code => active && setSnippet({ kind, code }))
      .catch(
        error => active && setSnippet({ kind, error: settingsErrorKey(error) })
      );
    return () => {
      active = false;
    };
  }, [client, kind]);

  const shown = snippet?.kind === kind ? snippet : null;

  async function copy(code: string) {
    await navigator.clipboard.writeText(code);
    setCopied(true);
  }

  let body;
  if (!shown) {
    body = (
      <p role="status" className="pw-muted">
        <Icon name="loading" size="sm" />
        {t('settingsScreen.website.loading')}
      </p>
    );
  } else if ('error' in shown) {
    body = (
      <Notice tone="warning" role="alert">
        <p>{t(shown.error)}</p>
      </Notice>
    );
  } else {
    body = (
      <>
        <figure className="pw-settings-embed">
          <figcaption>{t('settingsScreen.website.code')}</figcaption>
          <pre>
            <code>{shown.code}</code>
          </pre>
        </figure>
        <Button
          icon="share"
          label={t('settingsScreen.website.copy')}
          onClick={() => void copy(shown.code)}
        />
        {copied && (
          <Notice tone="success" role="status">
            <p>{t('settingsScreen.website.copied')}</p>
            <p>{t('settingsScreen.website.allow')}</p>
          </Notice>
        )}
      </>
    );
  }

  return (
    <div className="pw-settings-website">
      <RadioCards
        name="embedKind"
        label={t('settingsScreen.website.kind')}
        value={kind}
        onChange={value => {
          setKind(value as EmbedKind);
          setCopied(false);
        }}
        options={[
          {
            value: 'Frame',
            label: t('settingsScreen.website.frame'),
            hint: t('settingsScreen.website.frameHint'),
            icon: 'list',
          },
          {
            value: 'Script',
            label: t('settingsScreen.website.script'),
            hint: t('settingsScreen.website.scriptHint'),
            icon: 'link',
          },
        ]}
      />
      {body}
    </div>
  );
}

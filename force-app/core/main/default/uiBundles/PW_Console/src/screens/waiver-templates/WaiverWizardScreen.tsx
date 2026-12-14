import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import type {
  ConsoleClient,
  ProgramView,
  WaiverTemplateView,
} from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  ButtonLink,
  CheckboxField,
  Icon,
  Notice,
  Page,
  usePageHelp,
  useToast,
} from '@/ui';
import {
  useWizardAdapters,
  Wizard,
  type StepContentContext,
  type WizardDraft,
} from '@/wizard';
import {
  answersFrom,
  createWaiverWizard,
  paragraphs,
  pickedPrograms,
  WAIVER_WIZARD_HELP,
  WAIVER_WIZARD_ID,
  WAIVERS_ROUTE,
  type WaiverAnswers,
} from './waiverWizard';
import './waivers.css';

const PROGRAMS_ROUTE = '/programs';

interface Loaded {
  programs: ProgramView[];
  versions: WaiverTemplateView[];
  draft: WizardDraft | null;
}

/** One checkbox per live program; the answer keeps the picked Ids. */
function ProgramPicker({
  programs,
  context,
}: {
  programs: ProgramView[];
  context: StepContentContext<WaiverAnswers>;
}) {
  const { answers, setAnswer, i18n } = context;
  const picked = new Set(pickedPrograms(answers.programs));
  if (programs.length === 0) {
    return (
      <div className="pw-waivers-empty">
        <p>{i18n.t('waivers.wizard.programs.empty')}</p>
        <ButtonLink
          to={PROGRAMS_ROUTE}
          icon="list"
          label={i18n.t('waivers.wizard.programs.emptyAction')}
        />
      </div>
    );
  }
  const toggle = (id: string, on: boolean) => {
    const next = new Set(picked);
    if (on) next.add(id);
    else next.delete(id);
    setAnswer('programs', [...next].join(','));
  };
  return (
    <fieldset className="pw-waivers-picker">
      <legend className="pw-visually-hidden">
        {i18n.t('waivers.wizard.programs.legend')}
      </legend>
      {programs.map(program => (
        <CheckboxField
          key={program.programId}
          name={`program-${program.programId}`}
          label={program.name}
          checked={picked.has(program.programId)}
          onChange={on => toggle(program.programId, on)}
        />
      ))}
    </fieldset>
  );
}

/** The waiver text as the reader will see it. */
function TextPreview({ answers }: { answers: WaiverAnswers }) {
  const { t } = useI18n();
  return (
    <section
      className="pw-waivers-preview"
      aria-label={t('waivers.wizard.review.preview')}
    >
      <h3 className="pw-waivers-preview__title">
        {(answers.name ?? '').trim()}
      </h3>
      {paragraphs(answers.text).map((text, index) => (
        <p key={index}>{text}</p>
      ))}
    </section>
  );
}

/**
 * New waiver (#/waivers/new): the wizard, resumed from ?draft=, or started
 * from a live version with ?template= to make its next version.
 */
export function WaiverWizardScreen({ client }: { client: ConsoleClient }) {
  const { t } = useI18n();
  const toast = useToast();
  const navigate = useNavigate();
  const adapters = useWizardAdapters();
  const [params] = useSearchParams();
  const draftId = params.get('draft');
  const templateId = params.get('template');
  const [loaded, setLoaded] = useState<Loaded | null>(null);
  const [failed, setFailed] = useState(false);
  usePageHelp(WAIVER_WIZARD_HELP);

  useEffect(() => {
    let active = true;
    Promise.all([
      client.shiftGeneration.listPrograms({}),
      client.waiver.listTemplates(),
      draftId ? adapters.drafts.loadDraft(draftId) : Promise.resolve(null),
    ])
      .then(([programs, versions, saved]) => {
        if (!active) return;
        const live = programs.filter(p => p.status !== 'Closed');
        const base = versions.find(v => v.templateId === templateId);
        const draft =
          saved ??
          (base
            ? {
                wizardId: WAIVER_WIZARD_ID,
                stepId: 'name',
                stepNumber: 1,
                title: base.name,
                answers: answersFrom(base),
              }
            : null);
        setLoaded({ programs: live, versions, draft });
      })
      .catch(() => active && setFailed(true));
    return () => {
      active = false;
    };
  }, [client, adapters.drafts, draftId, templateId]);

  const definition = useMemo(
    () =>
      createWaiverWizard({
        client,
        programs: loaded?.programs ?? [],
        versions: loaded?.versions ?? [],
        programPicker: context => (
          <ProgramPicker programs={loaded?.programs ?? []} context={context} />
        ),
        preview: answers => <TextPreview answers={answers} />,
      }),
    [client, loaded]
  );

  const onExit = useCallback(() => {
    toast.show({ tone: 'success', message: t('waivers.wizard.stopped') });
    navigate(WAIVERS_ROUTE);
  }, [navigate, t, toast]);

  let body;
  if (failed) {
    body = <Notice tone="danger" title={t('waivers.wizard.loadFailed')} />;
  } else if (!loaded) {
    body = (
      <p role="status" className="pw-muted">
        <Icon name="loading" size="sm" />
        {t('common.wizard.loading')}
      </p>
    );
  } else {
    body = (
      <Wizard
        definition={definition}
        adapters={adapters}
        initialDraft={loaded.draft}
        onExit={onExit}
      />
    );
  }

  return (
    <Page
      title={t('waivers.wizard.title')}
      eyebrow={t('console.menu.section.people')}
      icon="waiver"
      intro={t('waivers.wizard.intro')}
      width="measure"
    >
      {body}
    </Page>
  );
}

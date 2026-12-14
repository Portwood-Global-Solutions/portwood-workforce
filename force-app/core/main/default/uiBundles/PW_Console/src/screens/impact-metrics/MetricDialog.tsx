import { useEffect, useState, type FormEvent } from 'react';
import type {
  ConsoleClient,
  ImpactMetricView,
  ProgramView,
} from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  CheckboxField,
  Dialog,
  Notice,
  SelectField,
  TextField,
} from '@/ui';
import {
  NAME_MAX,
  UNIT_MAX,
  checkMetric,
  problemFromError,
  toMetricDraft,
  type MetricAnswers,
  type Problem,
} from './impactMetrics';

const BLANK: MetricAnswers = {
  name: '',
  unit: '',
  programId: '',
  showOnPortal: false,
};

export interface MetricDialogProps {
  client: ConsoleClient;
  open: boolean;
  onOpenChange: (open: boolean) => void;
  onSaved: (metric: ImpactMetricView) => void;
}

/** New metric (drawn only while open, so each opening starts blank): its name, its unit, and the program that uses it (blank for every program). */
export function MetricDialog({
  client,
  open,
  onOpenChange,
  onSaved,
}: MetricDialogProps) {
  const { t } = useI18n();
  const [answers, setAnswers] = useState<MetricAnswers>(BLANK);
  const [programs, setPrograms] = useState<ProgramView[]>([]);
  const [problems, setProblems] = useState<Problem[]>([]);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    let active = true;
    client.shiftGeneration.listPrograms({}).then(
      found => active && setPrograms(found),
      () => active && setPrograms([])
    );
    return () => {
      active = false;
    };
  }, [client]);

  const set = (patch: Partial<MetricAnswers>) =>
    setAnswers(a => ({ ...a, ...patch }));
  const errorFor = (field: string) => {
    const problem = problems.find(p => p.field === field);
    return problem ? t(problem.key) : undefined;
  };
  const formProblem = problems.find(p => !p.field);

  const save = async (event?: FormEvent) => {
    event?.preventDefault();
    const found = checkMetric(answers);
    setProblems(found);
    if (found.length > 0) return;
    setBusy(true);
    try {
      const saved = await client.impact.saveMetric({
        draft: toMetricDraft(answers),
      });
      onSaved(saved);
    } catch (error) {
      setProblems([problemFromError(error)]);
    } finally {
      setBusy(false);
    }
  };

  const programOptions = [...programs]
    .sort((a, b) => a.name.localeCompare(b.name))
    .map(p => ({ value: p.programId, label: p.name }));

  return (
    <Dialog
      open={open}
      onOpenChange={onOpenChange}
      title={t('impactMetrics.form.title')}
      actions={
        <Button
          variant="go"
          icon="check"
          label={t('impactMetrics.form.save')}
          busy={busy}
          busyLabel={t('impactMetrics.form.saving')}
          onClick={() => void save()}
        />
      }
    >
      <form
        className="pw-impact-form"
        noValidate
        onSubmit={event => void save(event)}
      >
        <TextField
          name="name"
          label={t('impactMetrics.form.name')}
          hint={t('impactMetrics.form.nameHint')}
          required
          maxLength={NAME_MAX}
          value={answers.name}
          error={errorFor('name')}
          onChange={name => set({ name })}
        />
        <TextField
          name="unit"
          label={t('impactMetrics.form.unit')}
          hint={t('impactMetrics.form.unitHint')}
          required
          maxLength={UNIT_MAX}
          value={answers.unit}
          error={errorFor('unit')}
          onChange={unit => set({ unit })}
        />
        <SelectField
          name="programId"
          label={t('impactMetrics.form.program')}
          hint={t('impactMetrics.form.programHint')}
          options={programOptions}
          value={answers.programId}
          onChange={programId => set({ programId })}
        />
        <CheckboxField
          name="showOnPortal"
          label={t('impactMetrics.form.portal')}
          checked={answers.showOnPortal}
          onChange={showOnPortal => set({ showOnPortal })}
        />
        {formProblem && (
          <Notice tone="danger" role="alert" title={t(formProblem.key)} />
        )}
      </form>
    </Dialog>
  );
}

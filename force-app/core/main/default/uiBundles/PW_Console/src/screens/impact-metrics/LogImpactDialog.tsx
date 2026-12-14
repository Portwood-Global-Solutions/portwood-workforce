import { useEffect, useState, type FormEvent } from 'react';
import type {
  ConsoleClient,
  ImpactMetricView,
  ShiftView,
} from '@/api/generated';
import { toIsoDate, useI18n } from '@/i18n';
import {
  Button,
  DateField,
  Dialog,
  Notice,
  NumberField,
  SelectField,
} from '@/ui';
import {
  activeMetrics,
  checkEntry,
  pastShifts,
  problemFromError,
  refusedEntry,
  shiftDay,
  shiftRange,
  toEntry,
  type LogAnswers,
  type Problem,
} from './impactMetrics';

export interface LogImpactDialogProps {
  client: ConsoleClient;
  open: boolean;
  onOpenChange: (open: boolean) => void;
  /** Every metric; the picker offers only the active ones. */
  metrics: ImpactMetricView[];
  onSaved: (metric: ImpactMetricView, amount: number) => void;
}

function blank(): LogAnswers {
  return {
    metricId: '',
    shiftId: '',
    amount: '',
    entryDate: toIsoDate(new Date()),
  };
}

/** Log impact (drawn only while open, so each opening starts blank): a metric, the shift it came from, and how many. */
export function LogImpactDialog({
  client,
  open,
  onOpenChange,
  metrics,
  onSaved,
}: LogImpactDialogProps) {
  const { t, formatDate } = useI18n();
  const [answers, setAnswers] = useState<LogAnswers>(blank);
  const [shifts, setShifts] = useState<ShiftView[]>([]);
  const [problems, setProblems] = useState<Problem[]>([]);
  const [busy, setBusy] = useState(false);
  const choices = activeMetrics(metrics);

  useEffect(() => {
    let active = true;
    const now = new Date();
    client.shiftGeneration
      .listCalendar({
        query: { range: shiftRange(now), programIds: [], locationIds: [] },
      })
      .then(
        found => active && setShifts(pastShifts(found, now)),
        () => active && setShifts([])
      );
    return () => {
      active = false;
    };
  }, [client]);

  const set = (patch: Partial<LogAnswers>) =>
    setAnswers(a => ({ ...a, ...patch }));
  const pickShift = (shiftId: string) => {
    const shift = shifts.find(s => s.shiftId === shiftId);
    set(shift ? { shiftId, entryDate: shiftDay(shift) } : { shiftId });
  };
  const errorFor = (field: string) => {
    const problem = problems.find(p => p.field === field);
    return problem ? t(problem.key) : undefined;
  };
  const formProblem = problems.find(p => !p.field);

  const save = async (event?: FormEvent) => {
    event?.preventDefault();
    const found = checkEntry(answers);
    setProblems(found);
    if (found.length > 0) return;
    setBusy(true);
    try {
      const results = await client.impact.logImpact({
        entries: [toEntry(answers)],
      });
      const refused = refusedEntry(results);
      const metric = choices.find(m => m.metricId === answers.metricId);
      if (refused) setProblems([refused]);
      else if (metric) onSaved(metric, Number(answers.amount.trim()));
    } catch (error) {
      setProblems([problemFromError(error)]);
    } finally {
      setBusy(false);
    }
  };

  const shiftOptions = shifts.map(s => ({
    value: s.shiftId,
    label: t('impactMetrics.log.shiftOption', {
      role: s.roleName,
      program: s.programName,
      date: formatDate(s.startsAt),
    }),
  }));

  return (
    <Dialog
      open={open}
      onOpenChange={onOpenChange}
      title={t('impactMetrics.log.title')}
      actions={
        choices.length > 0 && (
          <Button
            variant="go"
            icon="check"
            label={t('impactMetrics.log.save')}
            busy={busy}
            busyLabel={t('impactMetrics.form.saving')}
            onClick={() => void save()}
          />
        )
      }
    >
      {choices.length === 0 ? (
        <Notice tone="info" title={t('impactMetrics.log.noMetrics')} />
      ) : (
        <form
          className="pw-impact-form"
          noValidate
          onSubmit={event => void save(event)}
        >
          <SelectField
            name="metricId"
            label={t('impactMetrics.log.metric')}
            required
            options={choices.map(m => ({ value: m.metricId, label: m.name }))}
            value={answers.metricId}
            error={errorFor('metricId')}
            onChange={metricId => set({ metricId })}
          />
          <SelectField
            name="shiftId"
            label={t('impactMetrics.log.shift')}
            hint={t('impactMetrics.log.shiftHint')}
            options={shiftOptions}
            value={answers.shiftId}
            onChange={pickShift}
          />
          <NumberField
            name="amount"
            label={t('impactMetrics.log.amount')}
            required
            decimals
            value={answers.amount}
            error={errorFor('amount')}
            onChange={amount => set({ amount })}
          />
          <DateField
            name="entryDate"
            label={t('impactMetrics.log.date')}
            required
            value={answers.entryDate}
            error={errorFor('entryDate')}
            onChange={entryDate => set({ entryDate })}
          />
          {formProblem && (
            <Notice tone="danger" role="alert" title={t(formProblem.key)} />
          )}
        </form>
      )}
    </Dialog>
  );
}

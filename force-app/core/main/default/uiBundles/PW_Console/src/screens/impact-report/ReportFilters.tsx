import type { FormEvent } from 'react';
import type { ProgramView } from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import { Button, Card, DateField, SelectField, TextField } from '@/ui';
import {
  GRANT_MAX,
  PERIODS,
  withPeriod,
  type Filters,
  type Period,
  type Problem,
} from './impactReport';

export interface ReportFiltersProps {
  filters: Filters;
  onChange: (filters: Filters) => void;
  programs: ProgramView[];
  problems: Problem[];
  busy: boolean;
  onShow: () => void;
}

/** The dates, program, and grant of the report, and the blue Show button. */
export function ReportFilters({
  filters,
  onChange,
  programs,
  problems,
  busy,
  onShow,
}: ReportFiltersProps) {
  const { t } = useI18n();
  const set = (patch: Partial<Filters>) => onChange({ ...filters, ...patch });
  const errorFor = (field: string) => {
    const problem = problems.find(p => p.field === field);
    return problem ? t(problem.key) : undefined;
  };
  const submit = (event: FormEvent) => {
    event.preventDefault();
    onShow();
  };
  // Typing a date makes the period Pick dates, so the choice never says something else.
  const setDate = (patch: Partial<Filters>) =>
    set({ ...patch, period: 'custom' });

  return (
    <Card title={t('impactReport.filters.title')} level={2}>
      <form className="pw-impact-report__filters" noValidate onSubmit={submit}>
        <SelectField
          name="period"
          label={t('impactReport.filters.period')}
          required
          options={PERIODS.map(p => ({
            value: p,
            label: t(`impactReport.filters.${p}` as MessageKey),
          }))}
          value={filters.period}
          onChange={period =>
            onChange(withPeriod(filters, period as Period, new Date()))
          }
        />
        <DateField
          name="startDate"
          label={t('impactReport.filters.start')}
          required
          value={filters.startDate}
          error={errorFor('startDate')}
          onChange={startDate => setDate({ startDate })}
        />
        <DateField
          name="endDate"
          label={t('impactReport.filters.end')}
          required
          value={filters.endDate}
          error={errorFor('endDate')}
          onChange={endDate => setDate({ endDate })}
        />
        <SelectField
          name="programId"
          label={t('impactReport.filters.program')}
          hint={t('impactReport.filters.programHint')}
          options={[...programs]
            .sort((a, b) => a.name.localeCompare(b.name))
            .map(p => ({ value: p.programId, label: p.name }))}
          value={filters.programId}
          onChange={programId => set({ programId })}
        />
        <TextField
          name="grantName"
          label={t('impactReport.filters.grant')}
          hint={t('impactReport.filters.grantHint')}
          maxLength={GRANT_MAX}
          value={filters.grantName}
          error={errorFor('grantName')}
          onChange={grantName => set({ grantName })}
        />
        <div className="pw-impact-report__go">
          <Button
            type="submit"
            variant="go"
            icon="next"
            label={t('impactReport.filters.show')}
            busy={busy}
            busyLabel={t('impactReport.filters.showing')}
          />
        </div>
      </form>
    </Card>
  );
}

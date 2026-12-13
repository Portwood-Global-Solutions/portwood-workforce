import { useEffect, useState, type FormEvent } from 'react';
import type {
  ImpactMetricView,
  IncidentKind,
  IncidentSeverity,
  PortalClient,
  YesNoUnsure,
} from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  Heading,
  Notice,
  NumberField,
  SelectField,
  TextAreaField,
  TextField,
} from '@/ui';
import {
  HURT,
  KINDS,
  SEVERITIES,
  isoDay,
  labelOf,
  messageFor,
} from './leadDayOf';

/** What every tool panel gets from the shift. */
interface PanelProps {
  client: PortalClient;
  shiftId: string;
  /** Closes the panel, says what happened, and reloads the roster. */
  onDone: (text: string) => void;
  /** Says why a call failed. */
  onFail: (error: unknown) => void;
  onCancel: () => void;
}

/** The panel's Save and Cancel buttons. */
function PanelButtons({
  save,
  busy,
  onCancel,
}: {
  save: string;
  busy: boolean;
  onCancel: () => void;
}) {
  const { t } = useI18n();
  return (
    <div className="pw-lead-day__buttons">
      <Button
        type="submit"
        label={save}
        icon="publish"
        variant="go"
        busy={busy}
      />
      <Button label={t('leadDayOf.cancel')} icon="close" onClick={onCancel} />
    </div>
  );
}

/** Add someone who showed up without signing up; they are checked in at once. */
export function WalkInPanel({
  client,
  shiftId,
  onDone,
  onFail,
  onCancel,
}: PanelProps) {
  const { t } = useI18n();
  const [firstName, setFirstName] = useState('');
  const [lastName, setLastName] = useState('');
  const [email, setEmail] = useState('');
  const [phone, setPhone] = useState('');
  const [missing, setMissing] = useState(false);
  const [busy, setBusy] = useState(false);

  const submit = async (event: FormEvent) => {
    event.preventDefault();
    if (!firstName.trim() || !lastName.trim()) {
      setMissing(true);
      return;
    }
    setBusy(true);
    try {
      const result = await client.hours.addLedWalkIn({
        request: {
          shiftId,
          firstName: firstName.trim(),
          lastName: lastName.trim(),
          email: email.trim() || null,
          phone: phone.trim() || null,
        },
      });
      const name = `${firstName.trim()} ${lastName.trim()}`;
      const added = t('leadDayOf.walkIn.added', { name });
      onDone(
        result.waiverNeeded
          ? `${added} ${t('leadDayOf.walkIn.waiver', { name })}`
          : added
      );
    } catch (error) {
      onFail(error);
    } finally {
      setBusy(false);
    }
  };

  const nameError = missing ? t('leadDayOf.walkIn.missing') : undefined;
  return (
    <form
      className="pw-lead-day__panel"
      aria-labelledby="pw-lead-walk-in"
      onSubmit={e => void submit(e)}
      noValidate
    >
      <Heading level={2} id="pw-lead-walk-in">
        {t('leadDayOf.walkIn.heading')}
      </Heading>
      <TextField
        name="firstName"
        label={t('leadDayOf.walkIn.firstName')}
        value={firstName}
        onChange={setFirstName}
        maxLength={40}
        required
        error={!firstName.trim() ? nameError : undefined}
        autoComplete="off"
      />
      <TextField
        name="lastName"
        label={t('leadDayOf.walkIn.lastName')}
        value={lastName}
        onChange={setLastName}
        maxLength={80}
        required
        error={!lastName.trim() ? nameError : undefined}
        autoComplete="off"
      />
      <TextField
        name="email"
        type="email"
        label={t('leadDayOf.walkIn.email')}
        value={email}
        onChange={setEmail}
        maxLength={80}
        autoComplete="off"
      />
      <TextField
        name="phone"
        type="tel"
        label={t('leadDayOf.walkIn.phone')}
        value={phone}
        onChange={setPhone}
        maxLength={40}
        autoComplete="off"
      />
      <PanelButtons
        save={t('leadDayOf.walkIn.save')}
        busy={busy}
        onCancel={onCancel}
      />
    </form>
  );
}

/** Type how much the team did for each active impact measure. */
export function ImpactPanel({
  client,
  shiftId,
  today,
  onDone,
  onFail,
  onCancel,
}: PanelProps & { today: Date }) {
  const { t } = useI18n();
  const [metrics, setMetrics] = useState<ImpactMetricView[] | null>(null);
  const [loadFailed, setLoadFailed] = useState<string | null>(null);
  const [values, setValues] = useState<Record<string, string>>({});
  const [empty, setEmpty] = useState(false);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    let live = true;
    client.impact.listActiveMetricsForLead().then(
      answer => {
        if (live) setMetrics(answer);
      },
      (error: unknown) => {
        if (live) setLoadFailed(labelOf(error));
      }
    );
    return () => {
      live = false;
    };
  }, [client]);

  const submit = async (event: FormEvent) => {
    event.preventDefault();
    const entries = (metrics ?? [])
      .filter(metric => (values[metric.metricId] ?? '').trim() !== '')
      .map(metric => ({
        metricId: metric.metricId,
        shiftId,
        value: Number(values[metric.metricId]),
        entryDate: isoDay(today),
      }));
    if (entries.length === 0) {
      setEmpty(true);
      return;
    }
    setBusy(true);
    try {
      const results = await client.impact.logLedImpact({ entries });
      const refused = results.find(result => !result.success);
      if (refused) onFail(new Error(refused.errorKey ?? 'PW_Error_Unexpected'));
      else onDone(t('leadDayOf.impact.saved'));
    } catch (error) {
      onFail(error);
    } finally {
      setBusy(false);
    }
  };

  let body;
  if (loadFailed) {
    body = (
      <Notice tone="danger" role="alert">
        {t(messageFor(loadFailed))}
      </Notice>
    );
  } else if (!metrics) {
    body = (
      <Notice tone="info" role="status">
        {t('leadDayOf.loading')}
      </Notice>
    );
  } else if (metrics.length === 0) {
    body = <p>{t('leadDayOf.impact.none')}</p>;
  } else {
    body = (
      <>
        {metrics.map((metric, index) => (
          <NumberField
            key={metric.metricId}
            name={`impact-${metric.metricId}`}
            label={t('leadDayOf.impact.value', {
              name: metric.name,
              unit: metric.unit,
            })}
            value={values[metric.metricId] ?? ''}
            onChange={value =>
              setValues({ ...values, [metric.metricId]: value })
            }
            decimals
            error={
              empty && index === 0 ? t('leadDayOf.impact.empty') : undefined
            }
          />
        ))}
        <PanelButtons
          save={t('leadDayOf.impact.save')}
          busy={busy}
          onCancel={onCancel}
        />
      </>
    );
  }
  return (
    <form
      className="pw-lead-day__panel"
      aria-labelledby="pw-lead-impact"
      onSubmit={e => void submit(e)}
      noValidate
    >
      <Heading level={2} id="pw-lead-impact">
        {t('leadDayOf.impact.heading')}
      </Heading>
      {body}
    </form>
  );
}

/** Report a problem or an injury on the shift; it starts Open for a coordinator. */
export function IncidentPanel({
  client,
  shiftId,
  onDone,
  onFail,
  onCancel,
}: PanelProps) {
  const { t } = useI18n();
  const [kind, setKind] = useState<IncidentKind>('Near Miss');
  const [severity, setSeverity] = useState<IncidentSeverity>('Low');
  const [hurt, setHurt] = useState<YesNoUnsure>('No');
  const [description, setDescription] = useState('');
  const [missing, setMissing] = useState(false);
  const [busy, setBusy] = useState(false);

  const submit = async (event: FormEvent) => {
    event.preventDefault();
    if (!description.trim()) {
      setMissing(true);
      return;
    }
    setBusy(true);
    try {
      await client.incidents.reportLedIncident({
        draft: {
          shiftId,
          occurredAt: new Date().toISOString(),
          kind,
          severity,
          anyoneHurt: hurt,
          description: description.trim(),
        },
      });
      onDone(t('leadDayOf.incident.sent'));
    } catch (error) {
      onFail(error);
    } finally {
      setBusy(false);
    }
  };

  const options = <T extends string>(list: [T, Parameters<typeof t>[0]][]) =>
    list.map(([value, key]) => ({ value, label: t(key) }));
  return (
    <form
      className="pw-lead-day__panel"
      aria-labelledby="pw-lead-incident"
      onSubmit={e => void submit(e)}
      noValidate
    >
      <Heading level={2} id="pw-lead-incident">
        {t('leadDayOf.incident.heading')}
      </Heading>
      <SelectField
        name="kind"
        label={t('leadDayOf.incident.kind.label')}
        value={kind}
        onChange={value => setKind(value as IncidentKind)}
        options={options(KINDS)}
      />
      <SelectField
        name="severity"
        label={t('leadDayOf.incident.severity.label')}
        value={severity}
        onChange={value => setSeverity(value as IncidentSeverity)}
        options={options(SEVERITIES)}
      />
      <SelectField
        name="hurt"
        label={t('leadDayOf.incident.hurt.label')}
        value={hurt}
        onChange={value => setHurt(value as YesNoUnsure)}
        options={options(HURT)}
      />
      <TextAreaField
        name="description"
        label={t('leadDayOf.incident.description')}
        value={description}
        onChange={setDescription}
        maxLength={2000}
        rows={4}
        required
        error={
          missing && !description.trim()
            ? t('leadDayOf.incident.missing')
            : undefined
        }
      />
      <PanelButtons
        save={t('leadDayOf.incident.send')}
        busy={busy}
        onCancel={onCancel}
      />
    </form>
  );
}

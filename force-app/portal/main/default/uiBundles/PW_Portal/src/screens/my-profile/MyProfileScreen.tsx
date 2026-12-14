import { useEffect, useState, type FormEvent } from 'react';
import { NOT_AUTHORIZED, usePortalClient } from '@/api/ApiProvider';
import { useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  Card,
  Notice,
  Page,
  SelectField,
  StatusBadge,
  Table,
  TextAreaField,
  TextField,
  type StatusTone,
  type TableColumn,
  type TableState,
} from '@/ui';
import {
  blankRequired,
  DEVICES_PAGE_SIZE,
  EMAIL_CHECK_CURRENT,
  EMAIL_TAKEN,
  knownLanguage,
  LANGUAGES,
  labelKeyOf,
  messageKeyFor,
  PROFILE_FIELDS,
  sortDevices,
  toSave,
  type DeviceSession,
  type MyProfile,
  type ProfileField,
  type Referral,
} from './myProfile';
import './myProfile.css';

interface Message {
  tone: StatusTone;
  text: string;
}

const NO_REFERRAL: Referral = { friendName: '', friendEmail: '', note: '' };

/**
 * My profile (#/profile): the volunteer's details, the devices they are
 * signed in on, and Refer a friend. A refused session is cleared by the
 * client (ApiProvider), so the route guard shows Sign in.
 */
export function MyProfileScreen() {
  const client = usePortalClient();
  const { t, has, formatDateTime } = useI18n();

  const [saved, setSaved] = useState<MyProfile>();
  const [profile, setProfile] = useState<MyProfile>();
  const [profileState, setProfileState] = useState<TableState>('loading');
  const [profileAttempt, setProfileAttempt] = useState(0);
  const [fieldErrors, setFieldErrors] = useState<
    Partial<Record<ProfileField, string>>
  >({});
  const [profileMessage, setProfileMessage] = useState<Message>();
  const [saving, setSaving] = useState(false);

  const [devices, setDevices] = useState<DeviceSession[]>([]);
  const [deviceState, setDeviceState] = useState<TableState>('loading');
  const [deviceAttempt, setDeviceAttempt] = useState(0);
  const [deviceMessage, setDeviceMessage] = useState<Message>();
  const [page, setPage] = useState(0);

  const [referral, setReferral] = useState<Referral>(NO_REFERRAL);
  const [referralErrors, setReferralErrors] = useState<
    Partial<Record<'friendName' | 'friendEmail', string>>
  >({});
  const [referralMessage, setReferralMessage] = useState<Message>();
  const [sending, setSending] = useState(false);

  useEffect(() => {
    let active = true;
    client.portalIdentity.getMyProfile().then(
      found => {
        if (!active) return;
        const clean = {
          ...found,
          preferredLanguage: knownLanguage(found.preferredLanguage),
        };
        setSaved(clean);
        setProfile(clean);
        setProfileState('ready');
      },
      () => active && setProfileState('error')
    );
    return () => {
      active = false;
    };
  }, [client, profileAttempt]);

  useEffect(() => {
    let active = true;
    client.portalIdentity.listMySessions().then(
      found => {
        if (!active) return;
        setDevices(sortDevices(found));
        setPage(0);
        setDeviceState('ready');
      },
      () => active && setDeviceState('error')
    );
    return () => {
      active = false;
    };
  }, [client, deviceAttempt]);

  // Each part reloads on its own, so checking the devices again never wipes
  // what someone has typed in the form.
  const retryProfile = () => {
    setProfileState('loading');
    setProfileAttempt(n => n + 1);
  };
  const retryDevices = () => {
    setDeviceState('loading');
    setDeviceAttempt(n => n + 1);
  };

  const required = t('myProfile.required');

  const save = async (event: FormEvent) => {
    event.preventDefault();
    if (!profile || !saved) return;
    setProfileMessage(undefined);
    const blanks = blankRequired(profile);
    if (blanks.length > 0) {
      setFieldErrors(Object.fromEntries(blanks.map(f => [f, required])));
      return;
    }
    setFieldErrors({});
    setSaving(true);
    try {
      const answer = await client.portalIdentity.saveMyProfile({
        profile: toSave(profile),
      });
      const clean = {
        ...answer,
        preferredLanguage: knownLanguage(answer.preferredLanguage),
      };
      setSaved(clean);
      setProfile(clean);
      setProfileMessage(savedMessage(answer));
    } catch (error) {
      const text = t(messageKeyFor(error, 'myProfile.saveFailed'));
      if (labelKeyOf(error) === EMAIL_TAKEN) {
        setFieldErrors({ email: text });
      } else if (labelKeyOf(error) !== NOT_AUTHORIZED) {
        setProfileMessage({ tone: 'danger', text });
      }
    } finally {
      setSaving(false);
    }
  };

  // A new email is not saved yet: the current address must say yes first,
  // then the new one. The email box keeps the email in use until then.
  const savedMessage = (answer: MyProfile): Message =>
    answer.messageKey === EMAIL_CHECK_CURRENT && answer.pendingEmail
      ? {
          tone: 'info',
          text: t(EMAIL_CHECK_CURRENT, {
            email: answer.email,
            newEmail: answer.pendingEmail,
          }),
        }
      : { tone: 'success', text: t('myProfile.saved') };

  const signOutDevice = async (device: DeviceSession) => {
    setDeviceMessage(undefined);
    try {
      const left = await client.portalIdentity.revokeMySession({
        sessionId: device.sessionId,
      });
      const sorted = sortDevices(left);
      setDevices(sorted);
      setPage(p =>
        Math.min(
          p,
          Math.max(0, Math.ceil(sorted.length / DEVICES_PAGE_SIZE) - 1)
        )
      );
      setDeviceMessage({
        tone: 'success',
        text: t('myProfile.devices.signedOut', { device: device.deviceLabel }),
      });
    } catch (error) {
      if (labelKeyOf(error) !== NOT_AUTHORIZED) {
        setDeviceMessage({
          tone: 'danger',
          text: t(messageKeyFor(error, 'myProfile.devices.signOutFailed')),
        });
      }
    }
  };

  const refer = async (event: FormEvent) => {
    event.preventDefault();
    setReferralMessage(undefined);
    const errors = {
      ...(referral.friendName.trim() ? {} : { friendName: required }),
      ...(referral.friendEmail.trim() ? {} : { friendEmail: required }),
    };
    setReferralErrors(errors);
    if (Object.keys(errors).length > 0) return;
    setSending(true);
    try {
      const answer = await client.portalIdentity.referFriend({
        referral: {
          friendName: referral.friendName.trim(),
          friendEmail: referral.friendEmail.trim(),
          note: referral.note?.trim() || null,
        },
      });
      const key: MessageKey = has(answer.messageKey)
        ? answer.messageKey
        : 'myProfile.refer.sent';
      setReferralMessage({ tone: 'success', text: t(key) });
      setReferral(NO_REFERRAL);
    } catch (error) {
      if (labelKeyOf(error) !== NOT_AUTHORIZED) {
        setReferralMessage({
          tone: 'danger',
          text: t(messageKeyFor(error, 'myProfile.refer.failed')),
        });
      }
    } finally {
      setSending(false);
    }
  };

  const setField = (field: keyof MyProfile) => (value: string) =>
    setProfile(current => current && { ...current, [field]: value });

  const lastUsed = (device: DeviceSession) =>
    device.lastUsedAt
      ? formatDateTime(device.lastUsedAt)
      : t('myProfile.devices.notUsed');

  const pages = Math.max(1, Math.ceil(devices.length / DEVICES_PAGE_SIZE));
  const shown = devices.slice(
    page * DEVICES_PAGE_SIZE,
    (page + 1) * DEVICES_PAGE_SIZE
  );
  const columns: TableColumn<DeviceSession>[] = [
    {
      id: 'device',
      header: t('myProfile.devices.device'),
      cell: device => device.deviceLabel,
      rowHeader: true,
    },
    {
      id: 'lastUsed',
      header: t('myProfile.devices.lastUsed'),
      cell: lastUsed,
    },
    {
      id: 'action',
      header: t('myProfile.devices.signOut'),
      cell: device =>
        device.current ? (
          <StatusBadge tone="info" label={t('myProfile.devices.this')} />
        ) : (
          <Button
            icon="close"
            label={t('myProfile.devices.signOut')}
            aria-label={`${t('myProfile.devices.signOut')}: ${device.deviceLabel}`}
            onClick={() => void signOutDevice(device)}
          />
        ),
    },
  ];

  return (
    <Page
      icon="people"
      eyebrow={t('myProfile.eyebrow')}
      title={t('myProfile.title')}
      intro={t('myProfile.intro')}
      width="measure"
    >
      <div className="pw-my-profile">
        <Card title={t('myProfile.details.title')} icon="people">
          {profileState === 'loading' && (
            <Notice tone="info" role="status">
              {t('myProfile.loading')}
            </Notice>
          )}
          {profileState === 'error' && (
            <Notice tone="danger" role="alert">
              {t('myProfile.loadFailed')}
              <Button
                icon="retry"
                label={t('common.action.retry')}
                onClick={retryProfile}
              />
            </Notice>
          )}
          {profile && (
            <form className="pw-my-profile__form" onSubmit={save} noValidate>
              {PROFILE_FIELDS.map(box => (
                <TextField
                  key={box.field}
                  name={box.field}
                  label={t(box.key)}
                  hint={
                    box.field === 'email'
                      ? t('myProfile.field.emailHint')
                      : undefined
                  }
                  type={box.type}
                  autoComplete={box.autoComplete}
                  required={box.required}
                  maxLength={box.max}
                  value={profile[box.field] ?? ''}
                  error={fieldErrors[box.field]}
                  onChange={setField(box.field)}
                />
              ))}
              <SelectField
                name="preferredLanguage"
                label={t('myProfile.field.language')}
                required
                value={profile.preferredLanguage}
                options={LANGUAGES.map(language => ({
                  value: language.value,
                  label: t(language.key),
                }))}
                onChange={setField('preferredLanguage')}
              />
              {profileMessage && (
                <Notice
                  tone={profileMessage.tone}
                  role={profileMessage.tone === 'danger' ? 'alert' : 'status'}
                >
                  {profileMessage.text}
                </Notice>
              )}
              <div>
                <Button
                  type="submit"
                  variant="go"
                  icon="check"
                  label={t('myProfile.save')}
                  busy={saving}
                  busyLabel={t('myProfile.saving')}
                />
              </div>
            </form>
          )}
        </Card>

        <Card
          title={
            deviceState === 'ready'
              ? t('myProfile.devices.titleCount', { count: devices.length })
              : t('myProfile.devices.title')
          }
          icon="clock"
        >
          <p>{t('myProfile.devices.intro')}</p>
          {deviceMessage && (
            <Notice
              tone={deviceMessage.tone}
              role={deviceMessage.tone === 'danger' ? 'alert' : 'status'}
            >
              {deviceMessage.text}
            </Notice>
          )}
          <Table
            caption={t('myProfile.devices.caption')}
            captionHidden
            columns={columns}
            rows={shown}
            rowKey={device => device.sessionId}
            state={deviceState}
            emptyMessage={t('myProfile.devices.empty')}
            emptyAction={
              <Button
                icon="retry"
                label={t('myProfile.devices.emptyAction')}
                onClick={retryDevices}
              />
            }
            onRetry={retryDevices}
          />
          {pages > 1 && (
            <nav
              className="pw-my-profile__pager"
              aria-label={t('myProfile.devices.caption')}
            >
              <Button
                icon="back"
                label={t('myProfile.devices.previous')}
                disabled={page === 0}
                onClick={() => setPage(page - 1)}
              />
              <span>
                {t('myProfile.devices.page', { page: page + 1, pages })}
              </span>
              <Button
                icon="next"
                iconPosition="end"
                label={t('myProfile.devices.next')}
                disabled={page >= pages - 1}
                onClick={() => setPage(page + 1)}
              />
            </nav>
          )}
        </Card>

        <Card title={t('myProfile.refer.title')} icon="invite">
          <p>{t('myProfile.refer.intro')}</p>
          <form className="pw-my-profile__form" onSubmit={refer} noValidate>
            <TextField
              name="friendName"
              label={t('myProfile.refer.name')}
              required
              maxLength={120}
              autoComplete="off"
              value={referral.friendName}
              error={referralErrors.friendName}
              onChange={value =>
                setReferral(r => ({ ...r, friendName: value }))
              }
            />
            <TextField
              name="friendEmail"
              label={t('myProfile.refer.email')}
              type="email"
              required
              maxLength={80}
              autoComplete="off"
              value={referral.friendEmail}
              error={referralErrors.friendEmail}
              onChange={value =>
                setReferral(r => ({ ...r, friendEmail: value }))
              }
            />
            <TextAreaField
              name="note"
              label={t('myProfile.refer.note')}
              hint={t('myProfile.refer.noteHint')}
              maxLength={500}
              rows={3}
              value={referral.note ?? ''}
              onChange={value => setReferral(r => ({ ...r, note: value }))}
            />
            {referralMessage && (
              <Notice
                tone={referralMessage.tone}
                role={referralMessage.tone === 'danger' ? 'alert' : 'status'}
              >
                {referralMessage.text}
              </Notice>
            )}
            <div>
              <Button
                type="submit"
                icon="publish"
                label={t('myProfile.refer.send')}
                busy={sending}
                busyLabel={t('myProfile.refer.sending')}
              />
            </div>
          </form>
        </Card>
      </div>
    </Page>
  );
}

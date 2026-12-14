/**
 * The Care part of the Data Requests service: the nightly retention purge and the follow-up after
 * Contact merges. Runs in user mode, as the admin who scheduled the job. Reached through
 * PW_DataRequestsServices.care().
 */
public with sharing class PW_DataRequestsCareService implements PW_IDataRequestsCareService {
    /** The most merges one followUpMerges call takes. */
    public static final Integer MAX_MERGES = 200;

    private static final String SETTINGS_RECORD = 'Default';
    private static final Integer DEFAULT_DECLINED_DAYS = 365;
    private static final Integer DEFAULT_MESSAGE_DAYS = 730;
    private static final Integer DEFAULT_REGISTRATION_DAYS = 730;
    private static final Integer DEFAULT_ERROR_LOG_DAYS = 30;

    @TestVisible
    private static PW_Settings__mdt settingsOverride;

    private final PW_DataRequestsCareSelector selector = new PW_DataRequestsCareSelector();

    /**
     * Purges one page of each kind of record the retention settings say to: declined applications,
     * messages, registrations on past events, and error logs. Nothing else is purged.
     * @param asOf the day the purge counts back from; null means today
     * @return how many of each were purged
     */
    public PW_RetentionRunResultDto runRetentionPurge(Date asOf) {
        PW_Settings__mdt settings = settingsOverride ?? PW_Settings__mdt.getInstance(SETTINGS_RECORD);
        Datetime now = Datetime.newInstance(asOf ?? Date.today(), Time.newInstance(0, 0, 0, 0));
        PW_RetentionRunResultDto result = new PW_RetentionRunResultDto();
        result.applicationsPurged = purge(
            selector.declinedApplicationsBefore(
                now.addDays(-days(settings?.PW_Declined_Retention_Days__c, DEFAULT_DECLINED_DAYS))
            )
        );
        result.messagesPurged = purge(
            selector.messagesBefore(now.addDays(-days(settings?.PW_Message_Retention_Days__c, DEFAULT_MESSAGE_DAYS)))
        );
        result.registrationsPurged = purge(
            selector.registrationsEndedBefore(
                now.addDays(-days(settings?.PW_Registration_Retention_Days__c, DEFAULT_REGISTRATION_DAYS))
            )
        );
        result.errorLogsPurged = purge(
            selector.errorLogsBefore(
                now.addDays(-days(settings?.PW_Error_Log_Retention_Days__c, DEFAULT_ERROR_LOG_DAYS))
            )
        );
        return result;
    }

    /**
     * After Contact merges, points every time entry, assignment, registration, and application still
     * on a merged Id at the survivor, then rebuilds each survivor's Lifetime Hours and Shifts
     * Completed. All or nothing.
     * @param merges the survivors and the Ids merged into them
     * @return how many merges were followed up
     */
    public Integer followUpMerges(List<PW_MergeFollowUpDto> merges) {
        Map<Id, Id> survivorOf = survivors(merges);
        Set<Id> mergedIds = survivorOf.keySet();
        List<SObject> moved = new List<SObject>();
        moved.addAll(repoint(selector.timeEntriesOf(mergedIds), PW_Time_Entry__c.PW_Contact__c, survivorOf));
        moved.addAll(repoint(selector.assignmentsOf(mergedIds), PW_Assignment__c.PW_Contact__c, survivorOf));
        moved.addAll(repoint(selector.registrationsOf(mergedIds), PW_Registration__c.PW_Registrant__c, survivorOf));
        moved.addAll(repoint(selector.applicationsOf(mergedIds), PW_Application__c.PW_Contact__c, survivorOf));
        Savepoint before = Database.setSavepoint();
        try {
            Database.update(moved, AccessLevel.USER_MODE);
            Database.update(rebuiltTotals(new Set<Id>(survivorOf.values())), AccessLevel.USER_MODE);
        } catch (DmlException error) {
            Database.rollback(before);
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, error.getMessage());
        }
        return merges.size();
    }

    // Maps each merged Id to its survivor, refusing more than 200 merges or a merge with no survivor.
    private static Map<Id, Id> survivors(List<PW_MergeFollowUpDto> merges) {
        if (merges == null || merges.size() > MAX_MERGES) {
            throw new PW_Exception('Too many merges at once').withLabelKey('PW_Error_Too_Many');
        }
        Map<Id, Id> survivorOf = new Map<Id, Id>();
        for (PW_MergeFollowUpDto followUp : merges) {
            if (followUp?.survivorId?.getSObjectType() != Contact.SObjectType) {
                throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Each merge needs a surviving Contact');
            }
            List<Id> mergedIds = followUp.mergedIds ?? new List<Id>();
            for (Id mergedId : mergedIds) {
                survivorOf.put(mergedId, followUp.survivorId);
            }
        }
        survivorOf.remove(null);
        return survivorOf;
    }

    private static List<SObject> repoint(List<SObject> rows, Schema.SObjectField field, Map<Id, Id> survivorOf) {
        for (SObject row : rows) {
            row.put(field, survivorOf.get((Id) row.get(field)));
        }
        return rows;
    }

    private List<Contact> rebuiltTotals(Set<Id> survivorIds) {
        List<Contact> people = new List<Contact>();
        Map<Id, PW_DataRequestsCareSelector.Totals> totals = selector.totalsOf(survivorIds);
        for (Id contactId : totals.keySet()) {
            people.add(
                new Contact(
                    Id = contactId,
                    PW_Lifetime_Hours__c = totals.get(contactId).hours,
                    PW_Shifts_Completed__c = totals.get(contactId).shifts
                )
            );
        }
        return people;
    }

    private static Integer purge(List<SObject> rows) {
        Database.delete(rows, AccessLevel.USER_MODE);
        return rows.size();
    }

    private static Integer days(Decimal configured, Integer fallback) {
        return configured == null || configured < 1 ? fallback : configured.intValue();
    }
}

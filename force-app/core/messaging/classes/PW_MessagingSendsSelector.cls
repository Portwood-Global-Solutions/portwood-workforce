/**
 * Reads for the Sends part of the Messaging service, in user mode: Messages still waiting to go
 * out, and the quiet hours of the people they go to. Reads that must work for the
 * portal guest user go through `PW_MessagingSendsSystem` instead.
 */
public inherited sharing class PW_MessagingSendsSelector extends PW_Selector {
    /** Status of a Message that has not gone out yet. */
    public static final String STATUS_QUEUED = 'Queued';
    private static final String DIRECTION_OUTBOUND = 'Outbound';
    private static final String CHANNEL_EMAIL = 'Email';
    // A Bulk Send keeps releasing Messages held for quiet hours after its first ones went out.
    private static final Set<String> BULK_RELEASING = new Set<String>{ 'Scheduled', 'Sending', 'Sent' };

    /**
     * The Message object.
     * @return PW_Message__c
     */
    protected override Schema.SObjectType getSObjectType() {
        return PW_Message__c.SObjectType;
    }

    /**
     * Fields a send needs.
     * @return the fields
     */
    protected override List<Schema.SObjectField> getFields() {
        return new List<Schema.SObjectField>{
            PW_Message__c.PW_Contact__c,
            PW_Message__c.PW_Broadcast__c,
            PW_Message__c.PW_Email_Address__c,
            PW_Message__c.PW_Subject__c,
            PW_Message__c.PW_Body__c,
            PW_Message__c.PW_Template_Name__c,
            PW_Message__c.PW_Related_Record_Id__c,
            PW_Message__c.PW_Status__c
        };
    }

    /**
     * Oldest first, so the longest-waiting email goes out first.
     * @return the order
     */
    protected override String getOrderBy() {
        return 'CreatedDate ASC, Id ASC';
    }

    /**
     * Email still Queued that a release may send: templated email (not part of a bulk send) held
     * for quiet hours or the daily limit, and the Messages of Scheduled Bulk Sends whose Send At
     * has come.
     * @param asOf the release time; Bulk Sends due by then are included
     * @param createdBefore templated Messages saved after this are left alone, so a send still
     *     being handed to Salesforce by its own job is not sent twice
     * @param maxRows the most rows to return
     * @return the Messages, oldest first
     */
    public List<PW_Message__c> selectHeld(Datetime asOf, Datetime createdBefore, Integer maxRows) {
        return (List<PW_Message__c>) queryWhere(
            'PW_Status__c = :queued AND PW_Direction__c = :outbound AND PW_Channel__c = :email AND (' +
                '(PW_Broadcast__c = NULL AND PW_Template_Name__c != NULL AND CreatedDate <= :createdBefore)' +
                ' OR (PW_Broadcast__r.PW_Status__c IN :releasing AND PW_Broadcast__r.PW_Send_At__c <= :asOf))',
            new Map<String, Object>{
                'queued' => STATUS_QUEUED,
                'outbound' => DIRECTION_OUTBOUND,
                'email' => CHANNEL_EMAIL,
                'releasing' => BULK_RELEASING,
                'createdBefore' => createdBefore,
                'asOf' => asOf
            },
            maxRows
        );
    }

    /**
     * The quiet hours of some people.
     * @param contactIds the Contacts
     * @return the Contacts the running user can see, by Id
     */
    public Map<Id, Contact> selectQuietHours(Set<Id> contactIds) {
        return new Map<Id, Contact>((List<Contact>) new QuietHoursSelector().selectById(contactIds));
    }

    /**
     * Each person's own quiet hours.
     */
    private inherited sharing class QuietHoursSelector extends PW_Selector {
        protected override Schema.SObjectType getSObjectType() {
            return Contact.SObjectType;
        }

        protected override List<Schema.SObjectField> getFields() {
            return new List<Schema.SObjectField>{ Contact.PW_Quiet_Start_Hour__c, Contact.PW_Quiet_End_Hour__c };
        }
    }
}

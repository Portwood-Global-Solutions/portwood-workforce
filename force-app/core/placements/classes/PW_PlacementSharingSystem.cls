/**
 * Shares each Placement Read with its Staff Supervisor and takes the share back from a supervisor who
 * is replaced (PLC-006, A43). Without sharing: share rows with an Apex sharing reason
 * (PW_Supervisor__c) can only be read, inserted, and deleted in system mode, and the person whose
 * save moves the supervisor does not own the shares. It only ever touches Supervisor shares.
 *
 * The share is Read: the model gives shift leads Read and never Edit on Placement. A blank supervisor
 * and the record's owner get no share. An inactive supervisor's share is refused by the platform; each
 * refusal is logged to PW_ErrorLog and the save goes on. For 200 Placements: one query and at most two
 * DML statements.
 */
public without sharing class PW_PlacementSharingSystem {
    private static final String SOURCE = 'PW_PlacementSharingSystem';
    private static final String READ = 'Read';

    /**
     * Gives each supervisor Read and deletes the old supervisor's share when Staff Supervisor changes.
     * @param placements Trigger.new
     * @param oldMap Trigger.oldMap on update; null on insert and undelete
     */
    public static void shareWithSupervisors(List<PW_Placement__c> placements, Map<Id, SObject> oldMap) {
        List<PW_Placement__Share> added = new List<PW_Placement__Share>();
        Map<Id, Id> replaced = new Map<Id, Id>();
        for (PW_Placement__c placement : placements) {
            Id before = (Id) oldMap?.get(placement.Id)?.get('PW_Supervisor_User__c');
            if (oldMap != null && placement.PW_Supervisor_User__c == before) {
                continue;
            }
            if (before != null) {
                replaced.put(placement.Id, before);
            }
            PW_Placement__Share share = shareFor(placement);
            if (share != null) {
                added.add(share);
            }
        }
        List<PW_ErrorLog.Entry> failures = new List<PW_ErrorLog.Entry>();
        List<PW_Placement__Share> stale = replaced.isEmpty() ? new List<PW_Placement__Share>() : oldShares(replaced);
        if (!stale.isEmpty()) {
            failures.addAll(logged(Database.delete(stale, false)));
        }
        if (!added.isEmpty()) {
            failures.addAll(logged(Database.insert(added, false), added));
        }
        PW_ErrorLog.log(failures);
    }

    // A Read share for the supervisor, or null for a blank supervisor or one who owns the Placement.
    private static PW_Placement__Share shareFor(PW_Placement__c placement) {
        Id supervisor = placement.PW_Supervisor_User__c;
        if (supervisor == null || supervisor == placement.OwnerId) {
            return null;
        }
        return new PW_Placement__Share(
            ParentId = placement.Id,
            UserOrGroupId = supervisor,
            AccessLevel = READ,
            RowCause = Schema.PW_Placement__Share.RowCause.PW_Supervisor__c
        );
    }

    // The Supervisor shares of the replaced supervisors, one query for every Placement.
    private static List<PW_Placement__Share> oldShares(Map<Id, Id> replaced) {
        List<PW_Placement__Share> stale = new List<PW_Placement__Share>();
        for (PW_Placement__Share share : [
            SELECT Id, ParentId, UserOrGroupId
            FROM PW_Placement__Share
            WHERE
                ParentId IN :replaced.keySet()
                AND UserOrGroupId IN :replaced.values()
                AND RowCause = :Schema.PW_Placement__Share.RowCause.PW_Supervisor__c
            WITH SYSTEM_MODE
        ]) {
            if (replaced.get(share.ParentId) == share.UserOrGroupId) {
                stale.add(share);
            }
        }
        return stale;
    }

    private static List<PW_ErrorLog.Entry> logged(List<Database.DeleteResult> results) {
        List<PW_ErrorLog.Entry> entries = new List<PW_ErrorLog.Entry>();
        for (Database.DeleteResult result : results) {
            if (!result.isSuccess()) {
                entries.add(entry('Delete an old supervisor\'s share', result.getErrors(), result.getId()));
            }
        }
        return entries;
    }

    private static List<PW_ErrorLog.Entry> logged(List<Database.SaveResult> results, List<PW_Placement__Share> shares) {
        List<PW_ErrorLog.Entry> entries = new List<PW_ErrorLog.Entry>();
        for (Integer i = 0; i < results.size(); i++) {
            if (!results[i].isSuccess()) {
                entries.add(entry('Share a Placement with its supervisor', results[i].getErrors(), shares[i].ParentId));
            }
        }
        return entries;
    }

    private static PW_ErrorLog.Entry entry(String what, List<Database.Error> errors, Id contextId) {
        List<String> messages = new List<String>();
        for (Database.Error error : errors) {
            messages.add(error.getStatusCode() + ': ' + error.getMessage());
        }
        PW_ErrorLog.Entry entry = new PW_ErrorLog.Entry(
            SOURCE,
            what + ': ' + String.join(messages, '; '),
            PW_ErrorLog.SEVERITY_ERROR
        );
        entry.contextId = contextId;
        return entry;
    }
}

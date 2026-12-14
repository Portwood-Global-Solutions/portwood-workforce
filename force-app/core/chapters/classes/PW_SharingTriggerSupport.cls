/**
 * Brings new and moved records to chapter sharing without each service calling it (A23). A one-line after
 * insert and after update trigger on each object in PW_ChaptersSharingRecords calls queueChanged, which
 * queues inserted rows and rows whose chapter path changed through Chapters.queueSharing, 200 at a time,
 * so each chunk gets its own PW_ChapterSharingQueue run. It never throws or blocks the save: when the
 * Chapters service is still a stub, the object is bypassed (PW_Trigger_Setting__c), or no Queueable is
 * left, it queues nothing and the nightly PW_ChapterSharingJob shares those rows.
 */
public inherited sharing class PW_SharingTriggerSupport {
    private static final Integer PER_CALL = 200;

    /**
     * Queues inserted rows, and updated rows whose chapter path changed, for sharing.
     * @param rows Trigger.new
     * @param oldRows Trigger.oldMap, or null after insert
     * @return how many rows were queued
     */
    public static Integer queueChanged(List<SObject> rows, Map<Id, SObject> oldRows) {
        if (rows == null || rows.isEmpty()) {
            return 0;
        }
        Schema.SObjectType recordType = rows[0].getSObjectType();
        PW_ChaptersSharingRecords.Row row = PW_ChaptersSharingRecords.rowOf(recordType);
        if (row == null || PW_TriggerHandler.isBypassed(recordType)) {
            return 0;
        }
        List<Id> changed = new List<Id>();
        for (SObject record : rows) {
            if (oldRows == null || moved(record, oldRows.get(record.Id), row.watched)) {
                changed.add(record.Id);
            }
        }
        return queue(changed);
    }

    private static Boolean moved(SObject record, SObject old, Set<String> watched) {
        for (String field : watched) {
            if (old == null || record.get(field) != old.get(field)) {
                return true;
            }
        }
        return false;
    }

    private static Integer queue(List<Id> recordIds) {
        Integer queued = 0;
        Integer start = 0;
        while (start < recordIds.size()) {
            List<Id> chunk = new List<Id>();
            for (Integer index = start; index < Math.min(start + PER_CALL, recordIds.size()); index++) {
                chunk.add(recordIds[index]);
            }
            start += PER_CALL;
            try {
                queued += PW_ChaptersServices.sharing().queueSharing(chunk);
            } catch (PW_Exception error) {
                PW_ErrorLog.log('PW_SharingTriggerSupport', error);
            }
        }
        return queued;
    }
}

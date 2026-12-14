/**
 * Scratch-only seed endpoint (SET-017, A38). It lives in force-app/scratch-only, a package directory
 * with no package (A34), so it is never packaged; a regression script checks that force-app/core and
 * force-app/portal never name it.
 *
 * npm run seed (tools/sample-data/load.ts) posts the Background Checks and Expense Claims it made up
 * here, with their sampled statuses. Their guard triggers (PW_BackgroundCheckGuard, PRV-015, and
 * PW_ExpenseClaimGuard, PRV-016) refuse any status but the first from outside Portwood code, and no
 * setting turns them off. This class is Portwood code: it turns PW_ProviderSlotsGuard on around one
 * save and off again in a finally block.
 *
 * Why system mode: the guarded fields are what it saves. It gives no one a right they lack: only a
 * user with Modify All Data, who could already change any record, gets past the 403; and only the
 * objects with a guard in score/contracts/provider-slots.yaml are taken (400 for any other).
 *
 * POST /services/apexrest/portwood/seed/guarded[?keyField=PW_Seed_Ref__c]
 * Body: the sObject Collections body for one object, {"allOrNone": true, "records": [...]}, at most 200.
 * With keyField the records are upserted on it, else inserted. The answer is the sObject Collections
 * answer: one {id, success, created, errors} per record, in order. Its messages are for the
 * maintainer running the seed, never shown in the app.
 */
@RestResource(urlMapping='/portwood/seed/guarded')
global with sharing class PW_SeedGuardedRecords {
    /** The objects with a guard in score/contracts/provider-slots.yaml. */
    @TestVisible
    private static final Set<String> GUARDED_OBJECTS = new Set<String>{
        'PW_Background_Check__c',
        'PW_Expense_Claim__c'
    };
    /** sObject Collections takes at most 200 records a request. */
    @TestVisible
    private static final Integer MAX_RECORDS = 200;
    private static final String ROLLED_BACK = 'ALL_OR_NONE_OPERATION_ROLLED_BACK';

    /** Saves one request's records past the guard and answers one result per record. */
    @HttpPost
    global static void save() {
        RestResponse response = RestContext.response;
        response.addHeader('Content-Type', 'application/json');
        if (!canModifyAllData()) {
            refuse(403, 'Only a user with Modify All Data may seed guarded records.');
            return;
        }
        SeedRequest input;
        try {
            input = new SeedRequest(RestContext.request);
        } catch (Exception error) {
            refuse(400, error.getMessage());
            return;
        }
        response.statusCode = 200;
        response.responseBody = Blob.valueOf(JSON.serialize(input.save()));
    }

    private static Boolean canModifyAllData() {
        List<UserPermissionAccess> access = [
            SELECT PermissionsModifyAllData
            FROM UserPermissionAccess
            WITH USER_MODE
            LIMIT 1
        ];
        return !access.isEmpty() && access[0].PermissionsModifyAllData == true;
    }

    private static void refuse(Integer status, String message) {
        RestResponse response = RestContext.response;
        response.statusCode = status;
        Map<String, String> error = new Map<String, String>{
            'errorCode' => status == 403 ? 'INSUFFICIENT_ACCESS' : 'INVALID_INPUT',
            'message' => message
        };
        response.responseBody = Blob.valueOf(JSON.serialize(new List<Map<String, String>>{ error }));
    }

    /** A request that passed every check: one guarded object, its records, and how to save them. */
    private with sharing class SeedRequest {
        private final List<SObject> records;
        private final SObjectField keyField;
        private final Boolean allOrNone;

        /**
         * Reads and checks a request.
         * @param request the REST request
         */
        SeedRequest(RestRequest request) {
            Map<String, Object> root = (Map<String, Object>) JSON.deserializeUntyped(request.requestBody.toString());
            List<Object> rows = (List<Object>) root.get('records');
            if (rows == null || rows.isEmpty() || rows.size() > MAX_RECORDS) {
                throw new SeedException('Send 1 to ' + MAX_RECORDS + ' records.');
            }
            String objectName = objectOf(rows);
            this.allOrNone = root.get('allOrNone') != false;
            this.keyField = keyFieldOf(objectName, request.params.get('keyField'));
            // A list of the object's own type, so upsert on a key field works.
            this.records = (List<SObject>) Type.forName('List<' + objectName + '>').newInstance();
            this.records.addAll((List<SObject>) JSON.deserialize(JSON.serialize(rows), List<SObject>.class));
        }

        /**
         * The one object every record names, when it has a guard.
         * @param rows the records as sent
         * @return the object's API name
         */
        private String objectOf(List<Object> rows) {
            Set<String> names = new Set<String>();
            for (Object row : rows) {
                Map<String, Object> attributes = (Map<String, Object>) ((Map<String, Object>) row).get('attributes');
                names.add(attributes == null ? '' : String.valueOf(attributes.get('type')));
            }
            String objectName = names.size() == 1 ? new List<String>(names)[0] : '';
            if (!GUARDED_OBJECTS.contains(objectName)) {
                throw new SeedException(
                    'Send records of one of ' + String.join(new List<String>(GUARDED_OBJECTS), ', ') + '.'
                );
            }
            return objectName;
        }

        /**
         * The external Id field to upsert on, or null to insert.
         * @param objectName the object
         * @param keyName the keyField parameter, if any
         * @return the field, or null
         */
        private SObjectField keyFieldOf(String objectName, String keyName) {
            if (String.isBlank(keyName)) {
                return null;
            }
            SObjectField field = Schema.getGlobalDescribe().get(objectName).getDescribe().fields.getMap().get(keyName);
            if (field == null || !field.getDescribe().isExternalId()) {
                throw new SeedException(keyName + ' is not an external Id field of ' + objectName + '.');
            }
            return field;
        }

        /**
         * Saves with the guard on, all or none when asked.
         * @return one result per record, in order
         */
        List<Result> save() {
            Savepoint start = Database.setSavepoint();
            List<Result> results = new List<Result>();
            PW_ProviderSlotsGuard.turnOn();
            try {
                if (keyField == null) {
                    for (Database.SaveResult saved : Database.insert(records, false, AccessLevel.SYSTEM_MODE)) {
                        results.add(new Result(saved.getId(), saved.isSuccess(), saved.getErrors()));
                    }
                } else {
                    for (
                        Database.UpsertResult saved : Database.upsert(records, keyField, false, AccessLevel.SYSTEM_MODE)
                    ) {
                        results.add(new Result(saved.getId(), saved.isCreated(), saved.getErrors()));
                    }
                }
            } finally {
                PW_ProviderSlotsGuard.turnOff();
            }
            if (allOrNone && !allSaved(results)) {
                Database.rollback(start);
                for (Result result : results) {
                    result.rollBack();
                }
            }
            return results;
        }

        private Boolean allSaved(List<Result> results) {
            for (Result result : results) {
                if (!result.success) {
                    return false;
                }
            }
            return true;
        }
    }

    /** One record's result, in the sObject Collections shape. */
    @TestVisible
    private class Result {
        private Id id;
        private Boolean success;
        private Boolean created;
        private final List<ResultError> errors = new List<ResultError>();

        /**
         * A record's result.
         * @param id the record Id, or null when it failed
         * @param created true when the save made the record
         * @param errors why it failed, empty when it saved
         */
        Result(Id id, Boolean created, List<Database.Error> errors) {
            this.id = id;
            this.success = errors.isEmpty();
            this.created = success && created;
            for (Database.Error error : errors) {
                this.errors.add(
                    new ResultError(String.valueOf(error.getStatusCode()), error.getMessage(), error.getFields())
                );
            }
        }

        /** A record saved in a request that failed as a whole is not in the org. */
        void rollBack() {
            if (success) {
                id = null;
                success = false;
                created = false;
                errors.add(
                    new ResultError(
                        ROLLED_BACK,
                        'Rolled back: another record in the request failed.',
                        new List<String>()
                    )
                );
            }
        }
    }

    /** One error, in the sObject Collections shape. */
    private class ResultError {
        private final String statusCode;
        private final String message;
        private final List<String> fields;

        /**
         * An error.
         * @param statusCode the status code
         * @param message what went wrong
         * @param fields the fields it is about
         */
        ResultError(String statusCode, String message, List<String> fields) {
            this.statusCode = statusCode;
            this.message = message;
            this.fields = fields;
        }
    }

    /** A request this class does not take. */
    private class SeedException extends Exception {
    }
}

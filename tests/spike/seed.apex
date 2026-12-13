// SPIKE ONLY seed for tests/spike. Run as an admin who has the PW_Spike_Admin permission set:
//   sf apex run --file tests/spike/seed.apex --target-org <your scratch org>
// The debug lines print the magic link key (PW_SPIKE_TOKEN) and an opportunity Id
// (PW_SPIKE_RECORD_ID). Only the key's SHA-256 digest is stored.
Account household = new Account(Name = 'PW Spike Volunteers');
insert household;
Contact volunteer = new Contact(FirstName = 'Riley', LastName = 'Spike', AccountId = household.Id);
insert volunteer;
List<PW_Spike_Opportunity__c> opportunities = new List<PW_Spike_Opportunity__c>{
    new PW_Spike_Opportunity__c(Name = 'Beach cleanup', PW_Published__c = true, PW_Starts_On__c = Date.today().addDays(7), PW_Location__c = 'North Beach', PW_Internal_Note__c = 'STAFF ONLY: gate code 4417'),
    new PW_Spike_Opportunity__c(Name = 'Food bank sort', PW_Published__c = true, PW_Starts_On__c = Date.today().addDays(14), PW_Location__c = 'Main warehouse', PW_Internal_Note__c = 'STAFF ONLY: short staffed'),
    new PW_Spike_Opportunity__c(Name = 'Draft gala setup', PW_Published__c = false, PW_Starts_On__c = Date.today().addDays(21), PW_Location__c = 'Hotel', PW_Internal_Note__c = 'STAFF ONLY: unpublished')
};
insert opportunities;
String key = EncodingUtil.base64Encode(Crypto.generateAesKey(256)).replace('+', '-').replace('/', '_').replace('=', '');
insert new PW_Spike_Session__c(
    PW_Contact__c = volunteer.Id,
    PW_Session_Digest__c = EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256', Blob.valueOf(key))),
    PW_Expires_At__c = System.now().addDays(30),
    PW_Revoked__c = false
);
System.debug(LoggingLevel.ERROR, 'PW_SPIKE_TOKEN=' + key);
System.debug(LoggingLevel.ERROR, 'PW_SPIKE_RECORD_ID=' + opportunities[0].Id);

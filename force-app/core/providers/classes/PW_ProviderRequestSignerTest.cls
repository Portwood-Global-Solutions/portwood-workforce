/**
 * Tests for PW_ProviderRequestSigner: a signed request checks out, any change to a signed field or
 * the Signature breaks it, and the key is derived from the pepper rather than being the pepper.
 */
@IsTest(testFor='ApexClass:PW_ProviderRequestSigner')
private class PW_ProviderRequestSignerTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static PW_Provider_Request__e request() {
        return new PW_Provider_Request__e(
            PW_Slot__c = 'Payment',
            PW_Adapter_Name__c = 'Demo',
            PW_Action__c = 'Checkout',
            PW_Record_Id__c = 'a0B000000000001AAA',
            PW_Correlation_Id__c = '0123456789abcdef0123456789abcdef',
            PW_Payload_Json__c = '{"amount":40}'
        );
    }

    @IsTest
    static void aSignedRequestIsValid() {
        System.runAs(runner()) {
            PW_Provider_Request__e signed = PW_ProviderRequestSigner.sign(request());
            Assert.areEqual(64, signed.PW_Signature__c.length(), 'A hex HMAC-SHA256');
            Assert.isTrue(PW_ProviderRequestSigner.isValid(signed), 'Valid as signed');
            signed.PW_Signature__c = signed.PW_Signature__c.toUpperCase();
            Assert.isTrue(PW_ProviderRequestSigner.isValid(signed), 'Hex case does not matter');
        }
    }

    @IsTest
    static void anyChangedFieldBreaksTheSignature() {
        System.runAs(runner()) {
            List<SObjectField> fields = new List<SObjectField>{
                PW_Provider_Request__e.PW_Slot__c,
                PW_Provider_Request__e.PW_Adapter_Name__c,
                PW_Provider_Request__e.PW_Action__c,
                PW_Provider_Request__e.PW_Record_Id__c,
                PW_Provider_Request__e.PW_Correlation_Id__c,
                PW_Provider_Request__e.PW_Payload_Json__c
            };
            for (SObjectField field : fields) {
                PW_Provider_Request__e signed = PW_ProviderRequestSigner.sign(request());
                signed.put(field, 'changed');
                Assert.isFalse(PW_ProviderRequestSigner.isValid(signed), 'Changed ' + field);
            }
            PW_Provider_Request__e blanked = PW_ProviderRequestSigner.sign(request());
            blanked.PW_Payload_Json__c = null;
            Assert.isFalse(PW_ProviderRequestSigner.isValid(blanked), 'Blanked details');
        }
    }

    @IsTest
    static void aWrongOrMissingSignatureIsRefused() {
        System.runAs(runner()) {
            PW_Provider_Request__e signed = PW_ProviderRequestSigner.sign(request());
            String good = signed.PW_Signature__c;
            signed.PW_Signature__c = (good.left(63) + (good.right(1) == '0' ? '1' : '0'));
            Assert.isFalse(PW_ProviderRequestSigner.isValid(signed), 'One character off');
            signed.PW_Signature__c = null;
            Assert.isFalse(PW_ProviderRequestSigner.isValid(signed), 'Unsigned');
            Assert.isFalse(PW_ProviderRequestSigner.isValid(null), 'No request');
        }
    }

    @IsTest
    static void theKeyIsDerivedFromThePepperNotThePepperItself() {
        System.runAs(runner()) {
            PW_Provider_Request__e signed = PW_ProviderRequestSigner.sign(request());
            String joined = String.join(
                new List<String>{
                    'Payment',
                    'Demo',
                    'Checkout',
                    'a0B000000000001AAA',
                    '0123456789abcdef0123456789abcdef',
                    '{"amount":40}'
                },
                '\n'
            );
            String pepper = PW_IdentitySystem.pepper();
            String derived = PW_Digest.hmacSha256Hex('provider-request', pepper);
            Assert.areEqual(
                PW_Digest.hmacSha256Hex(joined, derived),
                signed.PW_Signature__c,
                'Keyed with the derived key'
            );
            Assert.areNotEqual(
                PW_Digest.hmacSha256Hex(joined, pepper),
                signed.PW_Signature__c,
                'Not keyed with the pepper'
            );
        }
    }
}

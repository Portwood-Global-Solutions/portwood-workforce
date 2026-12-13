/**
 * Tests for PW_Exception and its subtypes.
 */
@IsTest(testFor='ApexClass:PW_Exception')
private class PW_ExceptionTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void subtypesCarryDefaultLabelKeys() {
        System.runAs(runner()) {
            Assert.areEqual(
                PW_Exception.LABEL_NOT_AUTHORIZED,
                PW_Exception.notAuthorized('detail').getLabelKey(),
                'NotAuthorized uses its label key'
            );
            Assert.areEqual(
                PW_Exception.LABEL_RATE_LIMITED,
                PW_Exception.rateLimited('detail').getLabelKey(),
                'RateLimited uses its label key'
            );
            Assert.areEqual(
                PW_Exception.LABEL_UNEXPECTED,
                new PW_Exception('detail').getLabelKey(),
                'The base uses the unexpected key'
            );
            Assert.areEqual(
                'detail',
                PW_Exception.notAuthorized('detail').getMessage(),
                'The detail is the technical message'
            );
        }
    }

    @IsTest
    static void validationTakesItsLabelKey() {
        System.runAs(runner()) {
            PW_Exception.ValidationException error = PW_Exception.validation('PW_Error_Shift_Full', 'full');
            Assert.areEqual('PW_Error_Shift_Full', error.getLabelKey(), 'The given label key is kept');
            Assert.areEqual(
                PW_Exception.LABEL_VALIDATION,
                PW_Exception.validation(null, 'x').getLabelKey(),
                'A blank key falls back to the validation key'
            );
        }
    }

    @IsTest
    static void withLabelKeyOverridesTheDefault() {
        System.runAs(runner()) {
            PW_Exception error = new PW_Exception('detail').withLabelKey('PW_Error_Custom');
            Assert.areEqual('PW_Error_Custom', error.getLabelKey(), 'withLabelKey sets the key');
        }
    }

    @IsTest
    static void subtypesAreCatchableAsTheBase() {
        System.runAs(runner()) {
            Boolean caught = false;
            try {
                throw PW_Exception.notAuthorized('detail');
            } catch (PW_Exception error) {
                caught = error instanceof PW_Exception.NotAuthorizedException;
            }
            Assert.isTrue(caught, 'A NotAuthorizedException is caught as a PW_Exception');
        }
    }

    @IsTest
    static void userMessageFallsBackWhenLabelsAreMissing() {
        System.runAs(runner()) {
            String missing = 'PW_Label_That_Does_Not_Exist';
            String message = new PW_Exception('detail').withLabelKey(missing).getUserMessage();
            Assert.isTrue(String.isNotBlank(message), 'A missing label still gives a message');
            Assert.areEqual(
                PW_Exception.labelText(PW_Exception.LABEL_UNEXPECTED),
                PW_Exception.labelText(missing),
                'A missing label falls back to the unexpected-error text'
            );
            Assert.isTrue(String.isNotBlank(PW_Exception.labelText(null)), 'A null key still gives text');
        }
    }
}

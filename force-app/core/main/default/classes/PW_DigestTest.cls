/**
 * Tests for PW_Digest.
 */
@IsTest(testFor='ApexClass:PW_Digest')
private class PW_DigestTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void sha256HexMatchesKnownVector() {
        System.runAs(runner()) {
            Assert.areEqual(
                'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
                PW_Digest.sha256Hex('abc'),
                'SHA-256 of abc must match the published test vector'
            );
            Assert.areEqual(PW_Digest.sha256Hex(''), PW_Digest.sha256Hex(null), 'Null digests like an empty string');
        }
    }

    @IsTest
    static void constantTimeEqualsComparesWholeValues() {
        System.runAs(runner()) {
            Assert.isTrue(PW_Digest.constantTimeEquals('abc', 'abc'), 'Equal values match');
            Assert.isFalse(PW_Digest.constantTimeEquals('abc', 'abd'), 'One different character fails');
            Assert.isFalse(PW_Digest.constantTimeEquals('abc', 'abcd'), 'Different lengths fail');
            Assert.isFalse(PW_Digest.constantTimeEquals('abcd', 'abc'), 'Different lengths fail either way round');
            Assert.isFalse(PW_Digest.constantTimeEquals(null, 'abc'), 'Null never matches');
            Assert.isFalse(PW_Digest.constantTimeEquals('abc', null), 'Null never matches');
            Assert.isTrue(PW_Digest.constantTimeEquals('', ''), 'Two empty values match');
        }
    }

    @IsTest
    static void randomUrlValuesAreWellFormedAndUnique() {
        System.runAs(runner()) {
            Set<String> seen = new Set<String>();
            for (Integer i = 0; i < 200; i++) {
                String value = PW_Digest.randomUrlValue();
                Assert.isTrue(PW_Digest.isUrlValue(value), 'Every random value is 43 base64url characters: ' + value);
                seen.add(value);
            }
            Assert.areEqual(200, seen.size(), '200 random values are all different');
        }
    }

    @IsTest
    static void isUrlValueRejectsBadInput() {
        System.runAs(runner()) {
            Assert.isFalse(PW_Digest.isUrlValue(null), 'Null is not a URL value');
            Assert.isFalse(PW_Digest.isUrlValue('short'), 'A short value is not a URL value');
            Assert.isFalse(PW_Digest.isUrlValue('a'.repeat(42) + '='), 'Padding is not allowed');
            Assert.isFalse(PW_Digest.isUrlValue('a'.repeat(42) + '\''), 'Quotes are not allowed');
            Assert.isTrue(PW_Digest.isUrlValue('a'.repeat(41) + '-_'), 'Dash and underscore are allowed');
        }
    }

    @IsTest
    static void randomDigitsKeepLengthAndRange() {
        System.runAs(runner()) {
            Set<String> seen = new Set<String>();
            Set<String> firstDigits = new Set<String>();
            for (Integer i = 0; i < 200; i++) {
                String code = PW_Digest.randomDigits(8);
                Assert.isTrue(Pattern.matches('[0-9]{8}', code), 'A code is eight digits: ' + code);
                seen.add(code);
                firstDigits.add(code.left(1));
            }
            Assert.isTrue(seen.size() > 190, 'Codes are spread out, not repeated');
            // Each first digit has a 1 in 10 chance, so all ten show up in 200 codes unless the
            // spread is skewed; a 0 there means leading zeros are kept, not dropped.
            Assert.areEqual(10, firstDigits.size(), 'Every first digit appears, 0 included: ' + firstDigits);
            Assert.areEqual(18, PW_Digest.randomDigits(18).length(), 'Eighteen digits keep their length');
        }
    }

    @IsTest
    static void randomDigitsRejectsBadCounts() {
        System.runAs(runner()) {
            for (Integer count : new List<Integer>{ null, 0, 19 }) {
                try {
                    PW_Digest.randomDigits(count);
                    Assert.fail('A digit count of ' + count + ' must be refused');
                } catch (PW_Exception.ValidationException error) {
                    Assert.areEqual(
                        PW_Exception.LABEL_VALIDATION,
                        error.getLabelKey(),
                        'The validation label key is set'
                    );
                }
            }
        }
    }

    @IsTest
    static void normalizeEmailTrimsAndLowercases() {
        System.runAs(runner()) {
            Assert.areEqual(
                'a.b@example.org',
                PW_Digest.normalizeEmail('  A.B@Example.ORG '),
                'Trimmed and lowercased'
            );
            Assert.areEqual('', PW_Digest.normalizeEmail(null), 'Null becomes empty');
        }
    }

    @IsTest
    static void hmacSha256HexMatchesKnownVectorAndNeedsAKey() {
        System.runAs(runner()) {
            Assert.areEqual(
                'f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8',
                PW_Digest.hmacSha256Hex('The quick brown fox jumps over the lazy dog', 'key'),
                'HMAC-SHA256 must match the published example'
            );
            Assert.areEqual(PW_Digest.hmacSha256Hex('', 'k'), PW_Digest.hmacSha256Hex(null, 'k'), 'Null is empty');
            try {
                PW_Digest.hmacSha256Hex('value', ' ');
                Assert.fail('A blank key must be refused');
            } catch (PW_Exception error) {
                Assert.isTrue(error.getMessage().contains('key'), 'The error names the key');
            }
        }
    }

    @IsTest
    static void randomHexIsSixtyFourHexCharacters() {
        System.runAs(runner()) {
            String first = PW_Digest.randomHex();
            Assert.isTrue(Pattern.matches('[0-9a-f]{64}', first), 'Hex of 32 bytes: ' + first);
            Assert.areNotEqual(first, PW_Digest.randomHex(), 'Values do not repeat');
        }
    }
}

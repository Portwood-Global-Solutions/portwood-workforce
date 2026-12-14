/**
 * Tests PW_FileTypes: PDF, PNG, JPEG, GIF, and HEIC are named from their first bytes and nothing
 * else is, whatever the name says (A41, RT-31).
 */
@IsTest(testFor='ApexClass:PW_FileTypes')
private class PW_FileTypesTest {
    private static String base64OfHex(String hex) {
        return EncodingUtil.base64Encode(EncodingUtil.convertFromHex(hex));
    }

    @IsTest
    static void documentsAndPicturesAreNamedFromTheirFirstBytes() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Map<String, String> typeByHex = new Map<String, String>{
                '255044462d312e370a25' => PW_FileTypes.PDF,
                '89504e470d0a1a0a0000000d' => PW_FileTypes.PNG,
                'ffd8ffe000104a464946' => PW_FileTypes.JPEG,
                '47494638396101000100' => PW_FileTypes.GIF,
                '47494638376101000100' => PW_FileTypes.GIF,
                '000000186674797068656963' => PW_FileTypes.HEIC,
                '0000001c667479706d696631' => PW_FileTypes.HEIC
            };
            for (String hex : typeByHex.keySet()) {
                Assert.areEqual(typeByHex.get(hex), PW_FileTypes.ofBase64(base64OfHex(hex)), 'From base64: ' + hex);
                Assert.areEqual(
                    typeByHex.get(hex),
                    PW_FileTypes.ofBytes(EncodingUtil.convertFromHex(hex)),
                    'From bytes: ' + hex
                );
            }
        }
    }

    @IsTest
    static void pagesScriptsAndProgramsAreUnknownWhateverTheName() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            List<String> attacks = new List<String>{
                '<html><body><script>alert(1)</script></body></html>',
                '<svg xmlns="http://www.w3.org/2000/svg" onload="alert(1)"/>',
                'MZ this is a program',
                'alert(1)',
                ' %PDF-1.7 with a space first'
            };
            for (String content : attacks) {
                Assert.isNull(PW_FileTypes.ofBase64(EncodingUtil.base64Encode(Blob.valueOf(content))), content);
                Assert.isNull(PW_FileTypes.ofBytes(Blob.valueOf(content)), content);
            }
            Assert.isNull(PW_FileTypes.ofBase64(base64OfHex('000000186674797061766966')), 'An AVIF brand is not HEIC');
            Assert.isNull(PW_FileTypes.ofBase64(base64OfHex('0000001866747970')), 'Too short for a brand');
        }
    }

    @IsTest
    static void blankOrBrokenInputIsUnknown() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Assert.isNull(PW_FileTypes.ofBase64(null), 'Nothing sent');
            Assert.isNull(PW_FileTypes.ofBase64(''), 'Blank');
            Assert.isNull(PW_FileTypes.ofBase64('%%%%not base64%%%%'), 'Not base64');
            Assert.isNull(PW_FileTypes.ofBytes(null), 'No bytes');
        }
    }

    @IsTest
    static void aLargeFileCostsOnlyItsFirstBytes() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            String pdf = EncodingUtil.base64Encode(Blob.valueOf('%PDF-1.7\n' + 'x'.repeat(2000000)));
            Integer before = Limits.getHeapSize();
            Assert.areEqual(PW_FileTypes.PDF, PW_FileTypes.ofBase64(pdf), 'A 2 MB PDF');
            Assert.isTrue(Limits.getHeapSize() - before < 10000, 'Reading the type took little heap');
        }
    }
}

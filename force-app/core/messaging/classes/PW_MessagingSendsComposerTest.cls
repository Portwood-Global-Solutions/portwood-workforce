/**
 * Tests for PW_MessagingSendsComposer: quiet hours and filling templates. The recipient and
 * template rules are tested through Messaging.sendTemplated in PW_MessagingSendsServiceTest.
 */
@IsTest(testFor='ApexClass:PW_MessagingSendsComposer')
private class PW_MessagingSendsComposerTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void quietHoursWrapPastMidnight() {
        System.runAs(runner()) {
            Assert.isTrue(PW_MessagingSendsComposer.isQuietHour(22, 21, 8), '22:00 is quiet from 21 to 8');
            Assert.isTrue(PW_MessagingSendsComposer.isQuietHour(3, 21, 8), '03:00 is quiet from 21 to 8');
            Assert.isFalse(PW_MessagingSendsComposer.isQuietHour(8, 21, 8), '08:00 is not quiet from 21 to 8');
            Assert.isTrue(PW_MessagingSendsComposer.isQuietHour(13, 12, 14), '13:00 is quiet from 12 to 14');
            Assert.isFalse(PW_MessagingSendsComposer.isQuietHour(14, 12, 14), '14:00 is not quiet from 12 to 14');
            Assert.isFalse(PW_MessagingSendsComposer.isQuietHour(5, 6, 6), 'Equal start and end means no quiet hours');
            Assert.isFalse(
                new PW_MessagingSendsComposer.QuietHours(Datetime.now()).holds('PW_Shift_Confirmation', null),
                'No Contact, no quiet hours'
            );
        }
    }

    @IsTest
    static void renderFillsAndClearsPlaceholders() {
        System.runAs(runner()) {
            Assert.areEqual(
                'Hi Ava, see ',
                PW_MessagingSendsComposer.render(
                    'Hi {name}, see {link}',
                    new Map<String, String>{ 'name' => 'Ava', 'link' => null }
                ),
                'Values fill and empty values clear'
            );
            Assert.areEqual(
                'Hi ',
                PW_MessagingSendsComposer.render('Hi {name}', null),
                'No values clears placeholders'
            );
        }
    }
}

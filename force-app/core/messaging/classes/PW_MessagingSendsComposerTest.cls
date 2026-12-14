/**
 * Tests for PW_MessagingSendsComposer: quiet hours, filling templates, and the greeting and footer
 * every email gets (MSG-009). The recipient and template rules are tested through
 * Messaging.sendTemplated in PW_MessagingSendsServiceTest.
 */
@IsTest(testFor='ApexClass:PW_MessagingSendsComposer')
private class PW_MessagingSendsComposerTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static Contact volunteer(String firstName, String language) {
        return PW_TestDataFactory.contact()
            .put('FirstName', firstName)
            .put('Email', firstName.toLowerCase() + '@example.org')
            .put('PW_Preferred_Language__c', language)
            .put('PW_Reminders_Enabled__c', true)
            .insertOne();
    }

    private static PW_TemplatedSendDto send(Id contactId, String templateKey, String firstName) {
        PW_TemplatedSendDto send = new PW_TemplatedSendDto();
        send.contactId = contactId;
        send.templateKey = templateKey;
        send.mergeValues = new Map<String, String>{ 'firstName' => firstName, 'shiftName' => 'Saturday Sort' };
        return send;
    }

    private static String bodyOf(PW_TemplatedSendDto send) {
        return new PW_MessagingSendsComposer(new List<PW_TemplatedSendDto>{ send }, Datetime.now())
            .compose(send)
            .message.PW_Body__c;
    }

    private static String labelIn(String name, String language, Map<String, String> values) {
        return PW_MessagingSendsComposer.render(System.Label.get('', name, language), values);
    }

    private static String footerIn(String language) {
        String orgName = PW_Settings__mdt.getInstance('Default')?.PW_Org_Display_Name__c ??
            UserInfo.getOrganizationName();
        return labelIn('PW_Email_Footer', language, new Map<String, String>{ 'orgName' => orgName });
    }

    private static String unsubscribeIn(String language) {
        String link = (PW_PortalAddress.baseUrl() ?? '') + '/#/messages';
        return labelIn('PW_Email_Footer_Unsubscribe', language, new Map<String, String>{ 'link' => link });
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

    @IsTest
    static void everyEmailHasAGreetingAndFooterInThePersonsLanguage() {
        System.runAs(runner()) {
            Contact ava = volunteer('Ava', 'en_US');
            Contact eva = volunteer('Eva', 'es');
            String english = bodyOf(send(ava.Id, 'PW_Shift_Reminder', 'Ava'));
            String spanish = bodyOf(send(eva.Id, 'PW_Shift_Reminder', 'Eva'));
            Map<String, String> avaName = new Map<String, String>{ 'firstName' => 'Ava' };
            Assert.isTrue(
                english.startsWith(labelIn('PW_Email_Greeting', 'en_US', avaName)),
                'English greeting: ' + english
            );
            Assert.isTrue(
                english.endsWith(footerIn('en_US') + ' ' + unsubscribeIn('en_US')),
                'English footer and unsubscribe link'
            );
            Assert.isTrue(english.contains('/#/messages'), 'The unsubscribe link opens message choices');
            Map<String, String> evaName = new Map<String, String>{ 'firstName' => 'Eva' };
            Assert.isTrue(
                spanish.startsWith(labelIn('PW_Email_Greeting', 'es', evaName)),
                'Spanish greeting: ' + spanish
            );
            Assert.isTrue(spanish.endsWith(footerIn('es') + ' ' + unsubscribeIn('es')), 'Spanish footer');
            Assert.areNotEqual(footerIn('en_US'), footerIn('es'), 'The footer is translated');
        }
    }

    @IsTest
    static void transactionalEmailHasNoUnsubscribeLineAndNoNameGreetingWorks() {
        System.runAs(runner()) {
            Contact ava = volunteer('Ava', 'en_US');
            String body = bodyOf(send(ava.Id, 'PW_Shift_Confirmation', null));
            Assert.isTrue(
                body.startsWith(System.Label.get('', 'PW_Email_Greeting_No_Name', 'en_US')),
                'No-name greeting'
            );
            Assert.isTrue(body.endsWith(footerIn('en_US')), 'The footer names the organization');
            Assert.isFalse(body.contains(unsubscribeIn('en_US')), 'A transactional email has no unsubscribe line');
        }
    }

    @IsTest
    static void twoHundredEmailsEachGetTheGreetingAndFooter() {
        System.runAs(runner()) {
            List<Contact> people = PW_TestDataFactory.contact()
                .put('Email', 'person@example.org')
                .put('PW_Reminders_Enabled__c', true)
                .insertMany(200);
            List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
            for (Contact person : people) {
                sends.add(send(person.Id, 'PW_Shift_Reminder', 'Ava'));
            }
            Test.startTest();
            PW_MessagingSendsComposer composer = new PW_MessagingSendsComposer(sends, Datetime.now());
            Integer framed = 0;
            Integer queriesAfterFirst;
            for (PW_TemplatedSendDto item : sends) {
                String body = composer.compose(item).message.PW_Body__c;
                framed += body.startsWith('Hi Ava') || body.endsWith(unsubscribeIn('en_US')) ? 1 : 0;
                queriesAfterFirst = queriesAfterFirst ?? Limits.getQueries();
            }
            Assert.areEqual(queriesAfterFirst, Limits.getQueries(), 'Nothing is read again for each email');
            Assert.isTrue(Limits.getQueries() <= 4, 'The people and the portal address fit the sendTemplated budget');
            Assert.isTrue(Limits.getCpuTime() < 3000, 'Framing 200 emails stays fast');
            Test.stopTest();
            Assert.areEqual(200, framed, 'Every email is framed');
        }
    }

    @IsTest
    static void aLabelMissingInSpanishFallsBackToEnglishAndIsLogged() {
        System.runAs(runner()) {
            Contact eva = volunteer('Eva', 'es');
            PW_MessagingSendsComposer.untranslated.add('PW_Email_Footer');
            Test.startTest();
            String body = bodyOf(send(eva.Id, 'PW_Shift_Reminder', 'Eva'));
            Test.stopTest();
            Assert.isTrue(
                body.endsWith(footerIn('en_US') + ' ' + unsubscribeIn('es')),
                'The footer is read in English'
            );
            List<PW_Error_Log__c> logs = [
                SELECT PW_Message__c, PW_Severity__c
                FROM PW_Error_Log__c
                WHERE PW_Source__c = 'PW_MessagingSendsComposer'
                WITH SYSTEM_MODE
                LIMIT 10
            ];
            Assert.areEqual(1, logs.size(), 'One log names the missing label');
            Assert.isTrue(logs[0].PW_Message__c.contains('PW_Email_Footer'), 'The log names the label');
        }
    }
}

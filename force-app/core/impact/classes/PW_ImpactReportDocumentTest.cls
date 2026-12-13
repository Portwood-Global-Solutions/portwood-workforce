/**
 * Tests for PW_ImpactReportDocument: safe CSV cells, rounding, the printed HTML, and the document
 * provider.
 */
@IsTest(testFor='ApexClass:PW_ImpactReportDocument')
private class PW_ImpactReportDocumentTest {
    /** A document provider that answers with a small file. */
    public class FakeProvider implements System.Callable {
        /**
         * Answers the impact report action.
         * @param action the action
         * @param args the arguments
         * @return a file for the impact report action, else text
         */
        public Object call(String action, Map<String, Object> args) {
            return action == PW_ImpactReportDocument.PROVIDER_ACTION && args.containsKey('report')
                ? (Object) Blob.valueOf('made')
                : 'no';
        }
    }

    private static PW_ImpactReportDto report(Boolean hidden) {
        PW_ImpactReportDto report = new PW_ImpactReportDto();
        report.range = new PW_DateRangeDto();
        report.range.startDate = Date.newInstance(2026, 11, 1);
        report.range.endDate = Date.newInstance(2026, 11, 30);
        report.hours = 12;
        report.hourlyRate = 34.79;
        report.valueOfTime = 417.48;
        report.unduplicatedVolunteers = 4;
        PW_ImpactRowDto row = new PW_ImpactRowDto();
        row.metricName = '<b>Meals</b>';
        row.unit = 'meals';
        row.programName = 'Food Pantry';
        row.suppressed = hidden;
        row.value = hidden ? null : 20;
        report.rows = new List<PW_ImpactRowDto>{ row };
        report.suppressedGroups = hidden ? 1 : 0;
        return report;
    }

    @IsTest
    static void writesSafeCsvCellsAndRoundsMoney() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Assert.areEqual('Ana Ruiz', PW_ImpactReportDocument.csvCell('Ana Ruiz'), 'Plain text stays as it is');
            Assert.areEqual('"Lee, Ann"', PW_ImpactReportDocument.csvCell('Lee, Ann'), 'A comma is quoted');
            Assert.areEqual('"say ""hi"""', PW_ImpactReportDocument.csvCell('say "hi"'), 'A quote is doubled');
            Assert.areEqual('\'=SUM(A1)', PW_ImpactReportDocument.csvCell('=SUM(A1)'), 'A formula is made plain text');
            Assert.areEqual('', PW_ImpactReportDocument.csvCell(null), 'Blank is empty');
            Assert.areEqual(86.98, PW_ImpactReportDocument.money(86.975), 'Half a cent rounds up');
            Assert.areEqual(0, PW_ImpactReportDocument.money(null), 'No amount is 0');
        }
    }

    @IsTest
    static void printsTheReportWithEscapedValues() {
        PW_ImpactReportDocument.settingsOverride = new PW_Settings__mdt(
            PW_Org_Display_Name__c = 'Riverside & Co',
            PW_Logo_File__c = ContentDocument.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
                '000000000AAA'
        );
        System.runAs(new User(Id = UserInfo.getUserId())) {
            String html = new PW_ImpactReportDocument(report(true), 'City Hunger Grant').toHtml();
            Assert.isTrue(html.contains('Riverside &amp; Co'), 'The organization name is shown, escaped');
            Assert.isTrue(html.contains('2026-11-01'), 'The dates are shown');
            Assert.isTrue(html.contains('City Hunger Grant'), 'The grant is shown');
            Assert.isTrue(html.contains('417.48'), 'The value of time is shown');
            Assert.isTrue(html.contains('&lt;b&gt;Meals&lt;/b&gt;'), 'An outcome name is escaped');
            Assert.isTrue(html.contains(System.Label.PW_Doc_Impact_Hidden), 'A hidden row says so');
            Assert.isFalse(html.contains('<img'), 'A logo file the user cannot see is left out');
            Assert.isNotNull(new PW_ImpactReportDocument(report(false), null).toPdf(), 'A PDF is made');
            Assert.isTrue(
                new PW_ImpactReportDocument(report(false), null).toCsv().toString().contains('20 meals'),
                'The CSV shows the amount'
            );
        }
    }

    @IsTest
    static void usesTheDocumentProviderWhenOneIsSet() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PW_ImpactReportDocument.providerOverride = 'PW_ImpactReportDocumentTest.FakeProvider';
            System.Callable provider = PW_ImpactReportDocument.provider();
            Assert.isNotNull(provider, 'The provider is made from its class name');
            Assert.areEqual(
                'made',
                new PW_ImpactReportDocument(report(false), null).fromProvider(provider, 'Word').toString(),
                'The provider makes the file'
            );
            PW_ImpactReportDocument.providerOverride = 'PW_No_Such_Class';
            Assert.isNull(PW_ImpactReportDocument.provider(), 'An unknown class is no provider');
            try {
                new PW_ImpactReportDocument(report(false), null).fromProvider(new FakeOther(), 'Word');
                Assert.fail('A provider that makes no file is refused');
            } catch (PW_Exception error) {
                Assert.areEqual(
                    'PW_Error_Rec_No_Document_Provider',
                    error.getLabelKey(),
                    'The refusal names the provider'
                );
            }
        }
    }

    /** A document provider that makes nothing. */
    public class FakeOther implements System.Callable {
        /**
         * Answers with text instead of a file.
         * @param action the action
         * @param args the arguments
         * @return text
         */
        public Object call(String action, Map<String, Object> args) {
            return 'nothing';
        }
    }
}

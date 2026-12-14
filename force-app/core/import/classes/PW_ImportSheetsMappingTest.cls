/**
 * Tests for PW_ImportSheetsMapping: refusing column matches that are not allowed.
 */
@IsTest(testFor='ApexClass:PW_ImportSheetsMapping')
private class PW_ImportSheetsMappingTest {
    @IsTest
    static void saveMappingRefusesBadMatches() {
        User staff = PW_ImportSheetsTestData.admin();
        System.runAs(staff) {
            PW_ImportPreviewDto staged = PW_ImportSheetsTestData.stage(
                'Volunteers',
                'people.csv',
                PW_ImportSheetsTestData.people(3)
            );
            PW_MappingInputDto noEmail = PW_ImportSheetsTestData.mapping(staged, null);
            noEmail.columns[2].targetField = null;
            PW_MappingInputDto unknownField = PW_ImportSheetsTestData.mapping(
                PW_ImportSheetsTestData.stage('Volunteers', 'b.csv', PW_ImportSheetsTestData.people(1)),
                null
            );
            unknownField.columns[4].targetField = 'Description';
            PW_MappingInputDto twice = PW_ImportSheetsTestData.mapping(
                PW_ImportSheetsTestData.stage('Volunteers', 'c.csv', PW_ImportSheetsTestData.people(1)),
                null
            );
            twice.columns[4].targetField = 'Email';
            PW_MappingInputDto badAction = PW_ImportSheetsTestData.mapping(
                PW_ImportSheetsTestData.stage('Volunteers', 'd.csv', PW_ImportSheetsTestData.people(1)),
                'Merge'
            );
            Map<String, PW_MappingInputDto> cases = new Map<String, PW_MappingInputDto>{
                'PW_Error_Mig_No_Email_Column' => noEmail,
                'PW_Error_Validation' => unknownField,
                'PW_Error_Not_Found' => new PW_MappingInputDto()
            };
            for (String key : cases.keySet()) {
                try {
                    PW_ImportSheetsTestData.service().saveMapping(cases.get(key));
                    Assert.fail('The mapping should be refused with ' + key);
                } catch (PW_Exception error) {
                    PW_ImportSheetsTestData.assertRefused(key, error);
                }
            }
            for (PW_MappingInputDto each : new List<PW_MappingInputDto>{ twice, badAction }) {
                try {
                    PW_ImportSheetsTestData.service().saveMapping(each);
                    Assert.fail('The mapping should be refused');
                } catch (PW_Exception error) {
                    PW_ImportSheetsTestData.assertRefused('PW_Error_Validation', error);
                }
            }
            Assert.areEqual(
                'Draft',
                [SELECT PW_Status__c FROM PW_Import_Batch__c WHERE Id = :staged.batchId WITH SYSTEM_MODE].PW_Status__c,
                'The batch stays a draft'
            );
        }
    }
}

/**
 * Tests for PW_ImportSheetsCsv: quoted cells, blank lines, and turning text into dates, date-times,
 * and numbers.
 */
@IsTest(testFor='ApexClass:PW_ImportSheetsCsv,ApexClass:PW_ImportSheetsValues')
private class PW_ImportSheetsCsvTest {
    @IsTest
    static void readsQuotedCellsAndTypes() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PW_ImportSheetsCsv sheet = new PW_ImportSheetsCsv()
                .read(EncodingUtil.base64Encode(Blob.valueOf('﻿Name,Note\r\n"Lee, Ann","She said ""hi"""\r\n\r\nBo,')));
            Assert.areEqual(new List<String>{ 'Name', 'Note' }, sheet.header, 'The header is read');
            Assert.areEqual(2, sheet.rows.size(), 'Blank lines are skipped');
            Assert.areEqual('Lee, Ann', sheet.rows[0].get('Name'), 'A quoted comma stays in the cell');
            Assert.areEqual('She said "hi"', sheet.rows[0].get('Note'), 'A doubled quote is one quote');
            Assert.areEqual(
                Date.newInstance(2026, 3, 1),
                PW_ImportSheetsValues.coerce(Contact.SObjectType, 'Birthdate', '2026-03-01'),
                'ISO dates are read'
            );
            Assert.areEqual(
                4.5,
                PW_ImportSheetsValues.coerce(PW_Time_Entry__c.SObjectType, 'PW_Hours__c', ' 4.5 '),
                'Numbers are read'
            );
            Assert.isNotNull(
                PW_ImportSheetsValues.coerce(PW_Shift__c.SObjectType, 'PW_Start__c', '2027-01-02T09:00:00Z'),
                'ISO date-times are read'
            );
            Assert.isNull(PW_ImportSheetsValues.coerce(Contact.SObjectType, 'Birthdate', ' '), 'Blank is null');
        }
    }
}

// Regression script for PLT-009 (API, through the Apex REST resources): A built-in PDF document provider.
// Skeleton written by tools/generators/regression from the @card:PLT-009 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLT-009 A built-in PDF document provider', () => {
    test.fixme('Out of the box, a milestone certificate is a PDF @card:PLT-009', { tag: '@api' }, async () => {
        // Tags: @card:PLT-009 @api @op:Recognition.issueCertificates
        // Given the default Portwood Settings, whose Document Provider is PW_PdfDocumentProvider
        // And "Ana Ruiz" earned the milestone "100 Hours"
        // When a coordinator issues Ana's certificate
        // Then a PDF file is saved for Ana's milestone and its link comes back
        //   """
        //   PW_Settings__mdt.Default.PW_Document_Provider__c = PW_PdfDocumentProvider
        //   """
    });

    test.fixme('With Document Provider blank, certificates are refused @card:PLT-009', { tag: '@api' }, async () => {
        // Tags: @card:PLT-009 @api @op:Recognition.issueCertificates @negative
        // Given Portwood Settings has Document Provider blank
        // When a coordinator issues Ana's certificate
        // Then the call is refused with "PW_Error_Rec_No_Document_Provider"
        // And no file is saved
    });
});

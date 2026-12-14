/**
 * Tests PortalIdentity.issueWelcomeLinks run as a user with no Portwood permission set, the way
 * Intake's auto-approval calls it as the Automated Process user (A39, IDN-012): the Contacts are
 * read in system mode, so the Active people with an email still get a link, and nobody else does.
 */
@IsTest(testFor='ApexClass:PW_PortalIdentitySignInService, ApexClass:PW_PortalIdentitySignInSystem')
private class PW_PortalIdentityWelcomeLinksTest {
    private static final String PORTAL = 'https://portal.example.org/volunteer';

    private static User noPortwoodAccess() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static List<PW_WelcomeLinkDto> linksFor(List<Id> contactIds) {
        return PW_PortalIdentityServices.signIn().issueWelcomeLinks(contactIds);
    }

    @IsTest
    static void theSystemWelcomesActivePeopleWithAnEmailOnly() {
        Contact ana = PW_TestDataFactory.contact()
            .withEmail('ana.ruiz@example.org')
            .withVolunteerStatus('Active')
            .insertOne();
        Contact ben = PW_TestDataFactory.contact().withEmail(null).withVolunteerStatus('Active').insertOne();
        Contact cy = PW_TestDataFactory.contact().withVolunteerStatus('Prospect').insertOne();
        PW_MagicLinkService.portalUrlOverride = PORTAL;
        List<PW_WelcomeLinkDto> links;
        System.runAs(noPortwoodAccess()) {
            links = linksFor(new List<Id>{ ana.Id, ben.Id, cy.Id });
        }
        Assert.areEqual(1, links.size(), 'Only Ana gets a link');
        Assert.areEqual(ana.Id, links[0].contactId, 'The link is Ana\'s');
        Assert.isTrue(links[0].loginLink.startsWith(PORTAL), 'It opens the portal');
        Assert.isTrue(links[0].expiresAt > Datetime.now().addDays(6), 'It lasts the Welcome Link Days');
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM PW_Login_Challenge__c WHERE PW_Contact__c IN (:ben.Id, :cy.Id) WITH SYSTEM_MODE],
            'No challenge for a person with no email or not Active'
        );
        String key = links[0].loginLink.substringAfter('#link=');
        Assert.isNotNull(
            PW_PortalIdentityServices.signIn().exchangeLink(key, 'Ana\'s phone').sessionKey,
            'Ana\'s link signs her in'
        );
        String again;
        try {
            PW_PortalIdentityServices.signIn().exchangeLink(key, 'Ana\'s phone');
        } catch (PW_Exception error) {
            again = error.getLabelKey();
        }
        Assert.areEqual(PW_PortalIdentitySignInService.LABEL_LINK_EXPIRED, again, 'Once');
    }

    @IsTest
    static void twoHundredPeopleStayWithinBudget() {
        List<Id> contactIds = new List<Id>(
            new Map<Id, Contact>(PW_TestDataFactory.contact().withVolunteerStatus('Active').insertMany(200)).keySet()
        );
        PW_MagicLinkService.portalUrlOverride = PORTAL;
        // The org makes its sign-in pepper once, on the first sign-in ever; an org in use has it.
        PW_IdentitySystem.pepper();
        Integer queries;
        Integer dml;
        Integer cpu;
        List<PW_WelcomeLinkDto> links;
        System.runAs(noPortwoodAccess()) {
            Test.startTest();
            links = linksFor(contactIds);
            queries = Limits.getQueries();
            dml = Limits.getDmlStatements();
            cpu = Limits.getCpuTime();
            Test.stopTest();
        }
        Assert.areEqual(200, links.size(), 'Everyone gets a link');
        Assert.areEqual(200, [SELECT COUNT() FROM PW_Login_Challenge__c WITH SYSTEM_MODE], 'One challenge each');
        Assert.isTrue(queries <= 2, 'Budget is 2 SOQL; used ' + queries);
        Assert.isTrue(dml <= 1, 'Budget is 1 DML; used ' + dml);
        Assert.isTrue(cpu <= 2000, 'Budget is 2000 ms CPU; used ' + cpu);
    }
}

/**
 * Tests for PW_PortalAddress: Portal Address is used only on the portal site's domains (red team
 * note R2).
 */
@IsTest(testFor='ApexClass:PW_PortalAddress')
private class PW_PortalAddressTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void acceptsOnlyHttpsAddressesOnTheGivenHosts() {
        Set<String> hosts = new Set<String>{ 'yourorg.my.site.com', 'volunteer.example.org' };
        Map<String, Boolean> expected = new Map<String, Boolean>{
            'https://yourorg.my.site.com/volunteer' => true,
            'https://YourOrg.My.Site.com' => true,
            ' https://volunteer.example.org/ ' => true,
            'https://yourorg.my.site.com.evil.example/volunteer' => false,
            'https://evil.example/yourorg.my.site.com' => false,
            'https://yourorg.my.site.com@evil.example/' => false,
            'https://yourorg.my.site.com:8443/volunteer' => false,
            'http://yourorg.my.site.com/volunteer' => false,
            'https://yourorg.my.site.com/volunteer?next=x' => false,
            'https://yourorg.my.site.com/volunteer#link=x' => false,
            '//yourorg.my.site.com/volunteer' => false,
            '' => false
        };
        System.runAs(runner()) {
            for (String address : expected.keySet()) {
                Assert.areEqual(
                    expected.get(address),
                    PW_PortalAddress.isOnHosts(address, hosts),
                    'Checked: ' + address
                );
            }
            Assert.isFalse(PW_PortalAddress.isOnHosts(null, hosts), 'No address is not allowed');
        }
    }

    @IsTest
    static void anAddressOffTheOrgsSiteDomainsIsNeverUsed() {
        System.runAs(runner()) {
            Assert.isNull(
                PW_PortalAddress.baseUrl('https://portal.example.com/volunteer'),
                'A host the org does not own gets no sign-in links'
            );
            Assert.isFalse(PW_PortalAddress.isOrgSiteAddress('https://portal.example.com'), 'Refused when saved');
            for (String host : PW_IdentitySystem.siteHosts()) {
                Assert.areEqual(
                    'https://' + host + '/volunteer',
                    PW_PortalAddress.baseUrl(' https://' + host + '/volunteer '),
                    'An address on an org site domain is used as typed'
                );
            }
        }
    }

    @IsTest
    static void aBlankAddressFallsBackToThePortalSite() {
        System.runAs(runner()) {
            String siteAddress = PW_IdentitySystem.portalSiteUrl(PW_PortalAddress.SITE_LABEL);
            Assert.areEqual(siteAddress, PW_PortalAddress.baseUrl(' '), 'Blank uses the active portal site');
            Assert.areEqual(siteAddress, PW_PortalAddress.baseUrl(null), 'Empty uses the active portal site');
            Assert.areEqual(
                PW_PortalAddress.baseUrl(PW_Settings__mdt.getInstance('Default')?.PW_Portal_Url__c),
                PW_PortalAddress.baseUrl(),
                'The setting is read from Portwood Settings'
            );
        }
    }

    @IsTest
    static void aSecondReadInOneTransactionCostsNoQuery() {
        System.runAs(runner()) {
            Integer before = Limits.getQueries();
            String first = PW_PortalAddress.baseUrl();
            Integer oneRead = Limits.getQueries() - before;
            String second = PW_PortalAddress.baseUrl();
            Assert.areEqual(first, second, 'The same address both times');
            Assert.areEqual(oneRead, Limits.getQueries() - before, 'Two reads cost the queries of one');
        }
    }
}

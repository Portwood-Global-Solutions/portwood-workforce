/**
 * Tests for PW_SourceNetwork: the rate-limit subject for a request's network.
 */
@IsTest(testFor='ApexClass:PW_SourceNetwork')
private class PW_SourceNetworkTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void ipSubjectsUsePlatformAddressesAndIpv6Networks() {
        System.runAs(runner()) {
            Map<String, String> expected = new Map<String, String>{
                '203.0.113.9' => '203.0.113.9',
                ' ' => PW_SourceNetwork.UNKNOWN,
                '2001:DB8:0:1::5' => '2001:db8:0:1::/64',
                '2001:0db8:0000:0001:aaaa:bbbb:cccc:dddd' => '2001:db8:0:1::/64',
                '[2001:db8::1]' => '2001:db8:0:0::/64',
                'fe80::1%eth0' => 'fe80:0:0:0::/64',
                '::1' => '0:0:0:0::/64',
                '::ffff:198.51.100.2' => '198.51.100.2',
                '64:ff9b::198.51.100.2' => '64:ff9b:0:0::/64'
            };
            for (String address : expected.keySet()) {
                Assert.areEqual(expected.get(address), PW_SourceNetwork.subject(address), address);
            }
            Assert.areEqual(PW_SourceNetwork.UNKNOWN, PW_SourceNetwork.subject(null), 'Null');
            RestContext.request = new RestRequest();
            RestContext.request.remoteAddress = '192.0.2.44';
            Assert.areEqual(
                '192.0.2.44',
                PW_SourceNetwork.subject('203.0.113.9'),
                'The platform address wins over one passed in'
            );
        }
    }
}

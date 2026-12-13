/**
 * The network a guest request comes from, as the subject for per-IP rate limits (red team RT-10,
 * note N9). Uses the IP address the platform reports (`RestContext.request.remoteAddress`), never
 * a header the client sends such as `X-Forwarded-For`.
 *
 * - An IPv4 address is used as is.
 * - An IPv6 address is cut to its /64 network, because one subscriber holds a whole /64 and could
 *   otherwise get a fresh limit for every address in it.
 * - An IPv4 address written as IPv6 (`::ffff:a.b.c.d`) is used as IPv4.
 * - No address at all becomes `unknown`: every such request shares one count, so leaving the
 *   address out never skips the limit.
 */
public inherited sharing class PW_SourceNetwork {
    /** The subject for requests that carry no IP address: they all share one count. */
    public static final String UNKNOWN = 'unknown';

    private static final Integer NETWORK_GROUPS = 4;
    private static final Integer ALL_GROUPS = 8;
    private static final String MAPPED_IPV4 = '::ffff:';

    /**
     * The rate-limit subject for the current request.
     * @param sourceIp an IP address the caller has from the platform, used only when
     *   `RestContext` reports none; may be null
     * @return the IPv4 address, the IPv6 /64 network, or `unknown`
     */
    public static String subject(String sourceIp) {
        RestRequest request = RestContext.request;
        String address = request == null ? null : request.remoteAddress;
        if (String.isBlank(address)) {
            address = sourceIp;
        }
        if (String.isBlank(address)) {
            return UNKNOWN;
        }
        address = address.trim().toLowerCase().removeStart('[').substringBefore(']').substringBefore('%');
        if (address.startsWith(MAPPED_IPV4) && address.contains('.')) {
            return address.removeStart(MAPPED_IPV4);
        }
        return address.contains(':') ? ipv6Network(address) : address;
    }

    private static String ipv6Network(String address) {
        List<String> groups = new List<String>();
        if (address.contains('::')) {
            List<String> head = groupsOf(address.substringBefore('::'));
            List<String> tail = groupsOf(address.substringAfter('::'));
            groups.addAll(head);
            for (Integer i = head.size() + tail.size(); i < ALL_GROUPS; i++) {
                groups.add('0');
            }
            groups.addAll(tail);
        } else {
            groups.addAll(groupsOf(address));
        }
        List<String> network = new List<String>();
        for (Integer i = 0; i < NETWORK_GROUPS; i++) {
            String trimmed = i < groups.size() ? groups[i].replaceFirst('^0+', '') : '';
            network.add(String.isBlank(trimmed) ? '0' : trimmed);
        }
        return String.join(network, ':') + '::/64';
    }

    // Splits IPv6 text into 16-bit groups; an IPv4 tail (a.b.c.d) counts as two groups.
    private static List<String> groupsOf(String text) {
        List<String> groups = new List<String>();
        if (String.isBlank(text)) {
            return groups;
        }
        for (String part : text.split(':')) {
            groups.add(part);
            if (part.contains('.')) {
                groups.add('0');
            }
        }
        return groups;
    }
}

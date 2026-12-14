/**
 * The private calendar feed calendar apps subscribe to: GET
 * /services/apexrest/portwood/v1/calendar/<feed key>.ics answers the ICS text of one volunteer's
 * upcoming shifts (Messaging.renderCalendarFeed).
 *
 * Calendar apps cannot send a portal session or a request body, so the feed key in the address is
 * the only secret, as with any private calendar link. Only its SHA-256 digest is stored, an unknown
 * key answers 404 and counts toward a per-network limit, and the volunteer can get a new link
 * (the old one stops at once) or turn the feed off.
 *
 * Without sharing because the site guest user has no object access of its own; the service reads
 * only the Contact whose feed digest matches the key and that Contact's own Assignments, through
 * PW_MessagingPreferencesSystem.
 */
@RestResource(urlMapping='/portwood/v1/calendar/*')
global without sharing class PW_GuestCalendarFeedResource {
    private static final String MAPPED_PATH = '/portwood/v1/calendar/';
    private static final Map<String, Integer> STATUS_OF = new Map<String, Integer>{
        'PW_Error_Not_Found' => 404,
        'PW_Error_Rate_Limited' => 429,
        'PW_Error_Not_Implemented' => 501
    };

    /**
     * Answers the ICS text for the feed key the last part of the address names.
     */
    @HttpGet
    global static void feed() {
        RestResponse response = RestContext.response;
        response.addHeader('Cache-Control', 'no-store');
        try {
            // Everything after the mapped path is the key: extra segments and traversal fail its
            // shape check, so they answer 404.
            String feedKey = RestContext.request.requestURI.substringAfter(MAPPED_PATH);
            response.responseBody = Blob.valueOf(PW_MessagingServices.preferences().renderCalendarFeed(feedKey));
            response.addHeader('Content-Type', 'text/calendar; charset=utf-8');
            response.statusCode = 200;
        } catch (PW_Exception error) {
            fail(response, error.getLabelKey());
        } catch (Exception error) {
            PW_ErrorLog.log('PW_GuestCalendarFeedResource', error);
            fail(response, PW_Exception.LABEL_UNEXPECTED);
        }
    }

    private static void fail(RestResponse response, String labelKey) {
        response.addHeader('Content-Type', 'application/json');
        response.statusCode = STATUS_OF.containsKey(labelKey) ? STATUS_OF.get(labelKey) : 500;
        response.responseBody = Blob.valueOf(
            JSON.serialize(
                new Map<String, String>{ 'labelKey' => labelKey, 'message' => PW_Exception.labelText(labelKey) }
            )
        );
    }
}

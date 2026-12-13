public with sharing class PW_BadCallout {
    public static String fetch() {
        HttpRequest request = new HttpRequest();
        request.setEndpoint('callout:PW_Somewhere/path');
        return new Http().send(request).getBody();
    }
}

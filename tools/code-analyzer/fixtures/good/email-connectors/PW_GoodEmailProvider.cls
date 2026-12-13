public with sharing class PW_GoodEmailProvider {
    // Inside the Email Connectors package, callouts are allowed.
    public static Integer send() {
        HttpRequest request = new HttpRequest();
        request.setEndpoint('callout:PW_SendGrid/v3/mail/send');
        return new Http().send(request).getStatusCode();
    }
}

public with sharing class PW_GoodIdentityMail {
    // Inside force-app/core/identity, PortalIdentity may send urgent mail.
    public static void send(List<PW_TemplatedSendDto> sends) {
        PW_MessagingSendsService.sendUrgent(sends);
    }
}

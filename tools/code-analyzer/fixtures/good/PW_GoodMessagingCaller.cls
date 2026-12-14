public with sharing class PW_GoodMessagingCaller {
    // Ordinary mail goes through sendTemplated; only PortalIdentity uses sendUrgent.
    public static void send(List<PW_TemplatedSendDto> sends) {
        PW_MessagingServices.sends().sendTemplated(sends);
    }
}

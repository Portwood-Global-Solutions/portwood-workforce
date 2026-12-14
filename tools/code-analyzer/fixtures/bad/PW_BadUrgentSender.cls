public with sharing class PW_BadUrgentSender {
    public static void remind(List<PW_TemplatedSendDto> sends, List<PW_TemplatedSendDto> more) {
        PW_MessagingSendsService.sendUrgent(sends);
        PW_MessagingSendsService.sendUrgent (more);
    }
}

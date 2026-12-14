/**
 * The Automated Process half of the Sender Address probe (MSG-015, A44). Scratch orgs only, never
 * packaged. A Portwood Sender Probe platform event runs this as the Automated Process user, the user
 * auto-approve's welcome email runs as; it sends one email through PW_EmailOutlet, which sets the
 * Sender Address, and logs the outcome to PW_ErrorLog for scripts/probes/sender-address.ts to read.
 * The log names who ran it and Salesforce's status code only, never an address or text.
 */
public with sharing class PW_SenderProbe {
    /** The error log source the probe script reads. */
    public static final String SOURCE = 'PW_SenderProbe';

    /**
     * Sends one probe email per event and logs each outcome.
     * @param probes the published probes
     */
    public static void send(List<PW_Sender_Probe__e> probes) {
        List<Messaging.SingleEmailMessage> messages = new List<Messaging.SingleEmailMessage>();
        for (PW_Sender_Probe__e probe : probes) {
            Messaging.SingleEmailMessage message = new Messaging.SingleEmailMessage();
            message.setToAddresses(new List<String>{ probe.PW_To__c });
            message.setSubject('Portwood sender probe');
            message.setPlainTextBody('This checks which address Portwood email can go from.');
            message.setSaveAsActivity(false);
            messages.add(message);
        }
        String who = 'ran as ' + UserInfo.getUserType();
        List<PW_ErrorLog.Entry> entries = new List<PW_ErrorLog.Entry>();
        try {
            for (PW_EmailOutlet.Result result : PW_EmailOutlet.send(messages)) {
                entries.add(
                    new PW_ErrorLog.Entry(
                        SOURCE,
                        (result.sent ? 'sent, ' : 'refused ' + result.statusCode + ', ') + who,
                        PW_ErrorLog.SEVERITY_INFO
                    )
                );
            }
        } catch (System.EmailException refused) {
            entries.add(new PW_ErrorLog.Entry(SOURCE, 'refused as a whole, ' + who, PW_ErrorLog.SEVERITY_INFO));
        }
        PW_ErrorLog.log(entries);
    }
}

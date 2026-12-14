/**
 * Scratch orgs only (MSG-015): hands each Portwood Sender Probe to PW_SenderProbe, which runs as the
 * Automated Process user, as platform event triggers do.
 */
trigger PW_SenderProbeTrigger on PW_Sender_Probe__e(after insert) {
    PW_SenderProbe.send(Trigger.new);
}

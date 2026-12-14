/**
 * Subscribes to the change events of Outgoing Provider Requests and sends the new and retried ones
 * (A33). Runs as the Automated Process user, the only one who publishes PW_Provider_Request__e.
 */
trigger PW_ProviderOutboxChangeTrigger on PW_Provider_Outbox__ChangeEvent(after insert) {
    new PW_ProviderOutboxChangeHandler().run();
}

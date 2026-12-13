/**
 * The Ranking reads in system mode, for scoreForShift only.
 *
 * Why system mode and without sharing: scoreForShift has system callers only (contract callers:
 * [system], exposure internal). Coverage waves and the nightly auto-fill run as whoever scheduled
 * them, and a shift lead's cover request runs as the portal guest user, which holds no object
 * permissions and no sharing by design (guest-safe endpoint standards). Each caller has already
 * checked the shift: staff in user mode, a lead by leading it. Nothing here goes back to a client:
 * the caller gets scores and uses them to choose whom to email.
 */
public without sharing class PW_MatchingRankingSystem extends PW_MatchingRankingSelector {
    /**
     * How the reads run: system mode.
     * @return AccessLevel.SYSTEM_MODE
     */
    protected override AccessLevel mode() {
        return AccessLevel.SYSTEM_MODE;
    }
}

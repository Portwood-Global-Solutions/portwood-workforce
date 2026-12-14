// A47 (MSG-003): clear calendar feed digests made under the old scheme.
//
// Before A47 the calendar feed key was HMAC(Contact Id, pepper), so it could be worked out again and
// never revoked. A47 keys are random, and every one made since then has a Calendar Feed Made On date.
// A digest with no date therefore came from the old scheme: clearing it stops that old link (it
// answers 404), and the volunteer makes a new one from My Schedule.
//
// Run once the A47 code is live in the org, as an admin:
//   sf apex run -o <org> -f scripts/migrations/a47-clear-old-calendar-feeds.apex
// Both fields are Apex-only and anonymous Apex cannot use system mode, so the work is done by
// PW_MessagingPreferencesSystem.clearOldCalendarFeeds(), 200 Contacts a statement. One run clears
// up to 9,800 (49 statements); run it again until it prints "remaining: 0". It prints only counts,
// never a Contact or a digest.
Integer maxRounds = 49;

Integer totalCleared = 0;
Integer round = 0;
Integer lastRound = -1;
while (round < maxRounds && lastRound != 0) {
    lastRound = PW_MessagingPreferencesSystem.clearOldCalendarFeeds();
    totalCleared += lastRound;
    round++;
}
System.debug(
    LoggingLevel.ERROR,
    'A47 calendar feeds cleared: ' +
        totalCleared +
        ', remaining: ' +
        PW_MessagingPreferencesSystem.countOldCalendarFeeds()
);

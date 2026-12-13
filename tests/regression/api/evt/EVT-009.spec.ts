// Regression script for EVT-009 (API, through the Apex REST resources): Event registration service: ticket types for staff.
// Skeleton written by tools/generators/regression from the @card:EVT-009 scenarios in
// score/acceptance/evt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('EVT-009 Event registration service: ticket types for staff', () => {
    test.fixme('Staff see each ticket type with the seats it has left @card:EVT-009', { tag: '@api' }, async () => {
        // Tags: @card:EVT-009 @api @op:EventRegistration.listEvents
        // Given a Published Event "Spring Fun Run" today with Ticket Types "Adult" at price 0 with Capacity 50 and "Supporter" at price 25.00 with no capacity
        // And 12 Registered seats on "Adult" and an inactive Ticket Type "Staff Comp"
        // And event staff with the PW_Event_Staff permission set group
        // When the event staff list today's events
        // Then "Spring Fun Run" has ticketTypes "Adult" (price 0, remaining 38) and "Supporter" (price 25.00, remaining blank), and not "Staff Comp"
        // And the call stays within 4 SOQL queries
    });
});

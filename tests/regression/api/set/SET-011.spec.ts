// Regression script for SET-011 (API, through the Apex REST resources): Setup service: list staff users.
// Skeleton written by tools/generators/regression from the @card:SET-011 scenarios in
// score/acceptance/set.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SET-011 Setup service: list staff users', () => {
    test.fixme('List the staff users an admin can give Portwood groups to @card:SET-011', { tag: '@api' }, async () => {
        // Tags: @card:SET-011 @api @op:Setup.listStaffUsers
        // Given an admin
        // And active staff users "Dev Shah" with no Portwood group and "Cara Diaz" with the "PW_Coordinator" group
        // And an inactive staff user "Ina Old", a portal user "Pat Gray", and the site guest user
        // When the admin calls Setup.listStaffUsers
        // Then the answer lists "Cara Diaz" with groups ["PW_Coordinator"] and then "Dev Shah" with no groups, each with userId, name, and email
        //   """
        //   StaffUserView = { userId, name, email, groups: List<PortwoodGroup> }
        //   """
        // And it lists the admin too, and never "Ina Old", "Pat Gray", or the guest user
    });

    test.fixme('A coordinator cannot list staff users @card:SET-011', { tag: '@api' }, async () => {
        // Tags: @card:SET-011 @api @op:Setup.listStaffUsers @negative
        // Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // When "Casey Coordinator" calls Setup.listStaffUsers
        // Then the call is refused with "PW_Error_Set_Not_Admin"
    });

    test.fixme('List staff users stops at 200 @card:SET-011', { tag: '@api' }, async () => {
        // Tags: @card:SET-011 @api @op:Setup.listStaffUsers @bulk
        // Given an admin and 250 active staff users
        // When the admin calls Setup.listStaffUsers
        // Then the answer has 200 StaffUserViews, the first 200 by name
        // And the call stays within 2 SOQL queries and 0 DML statements
    });
});

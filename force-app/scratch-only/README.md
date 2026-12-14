# Scratch-only metadata

Deployed to scratch orgs for tests, seeding, and regression scripts, and never packaged: it belongs to no
package in `sfdx-project.json`. Examples are the seed class for guarded records (SET-017), the change data
capture channel member for the provider outbox (PRV-013), and the scratch mailbox (MSG-014). Nothing in
`force-app/core` or `force-app/portal` may name anything here.

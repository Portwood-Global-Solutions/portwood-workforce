# Roadmap

Portwood Volunteers is free, open source, and built in the open. This page is an honest view of the plan, not a promise of dates. The order is set; the timing depends on testing and review.

**Want to shape it?** Start a [Discussion](https://github.com/Portwood-Global-Solutions/portwood-volunteers/discussions) or open a [feature request](https://github.com/Portwood-Global-Solutions/portwood-volunteers/issues/new?template=feature_request.yml).

The work happens in five stages. Each stage ends with a check in a real Salesforce org before the next one starts.

## Stage 1: The foundation (now)

The groundwork everything else is built on.

- One machine-readable description of the app (the "score") and the generators that turn it into code.
- The data model and the core Apex frameworks.
- Automated checks on every change: a fresh test org, tests, Code Analyzer at zero.
- The design system, the shared component library, and the wizard engine.
- A test of the volunteer portal for guest users, to settle how the portal is built.
- How-to articles with step-by-step pictures, and the in-app help that ships them.

## Stage 2: Features and screens

Every module gets its services and its screens, built against sample data.

- Volunteer applications and review, waivers and e-signature, programs, roles, and shifts.
- Matching volunteers to shifts, day-of check-in, and hours.
- Messages, recognition, events, screening, training, groups and families, and more.
- The Portwood Console for staff and the volunteer portal.
- Reports and dashboards using standard Salesforce reports.

## Stage 3: Putting it together

- The screens connected to live data.
- The Insights page, large-org mode with Experience Cloud logins, and the Portwood DocGen add-on.
- The optional email connectors and the slots for background checks, payments, donations, and stipends (your own provider plugs in; Portwood makes no callouts).
- An importer for Volunteers for Salesforce data.
- Full end-to-end journeys tested from an installed package.

## Stage 4: Hardening

- A security review of the portal and every guest page.
- Volume and speed tests, accessibility checks, and translations.
- Upgrade and uninstall rehearsals, so updates keep every record.

## Stage 5: First release

- Released package versions with install links.
- The docs site, built from the same how-to articles.
- A demo org with sample data that anyone can spin up from this repo.
- Release notes in the [changelog](CHANGELOG.md).

## Not planned

These would break our promises, so they are left out:

- **AI features**: no Einstein, Agentforce, or AI matching.
- **Text messages and Slack or Teams alerts**: they need an outside service. Reminders go by email, and staff get Salesforce notifications.
- **Native phone apps**: the portal works on any phone and can be added to the home screen.
- **Paid Salesforce add-ons**: everything runs on Enterprise Edition features.

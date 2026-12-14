# Portwood Workforce

Free, open-source volunteer, workforce, and event management for Salesforce. Portwood Workforce takes an organization from a volunteer's first sign-up to logged hours and a thank-you: applications, waivers, shifts, check-in, hours, and recognition, all inside your own Salesforce org.

[License: Apache 2.0](LICENSE) | [Roadmap](ROADMAP.md) | [How-to articles](docs/how-to/README.md) | [Contributing](CONTRIBUTING.md) | [Security](SECURITY.md) | [Website](https://portwood.dev)

> **Status: in development.** Portwood Workforce is being built in the open and is not ready for production orgs yet. There is no installable package today. Watch this repo or the [roadmap](ROADMAP.md) for the first release.

---

## Who it is for

Nonprofits, schools, faith groups, and any team that runs volunteers and events on Salesforce, especially small teams with a part-time coordinator and no Salesforce developer. Shifts, roles, and hours are built so other kinds of workers can be added later.

| You are | You use |
| --- | --- |
| A volunteer coordinator | The **Portwood Console**, a staff app for programs, shifts, applications, rosters, and hours |
| A shift or site lead | Lead tools in the volunteer portal. No Salesforce license needed |
| A volunteer or group leader | The **volunteer portal** on any phone or computer. Sign in with a link sent by email. No password and no Salesforce license |
| An org admin | A guided setup page, sample data, and Portwood Settings |

Every task that people do more than once is a step-by-step wizard: one question per step, one blue button to go, and one red button to stop and save a draft.

## Our promises

- **No AI.** No Einstein, Agentforce, or other AI features. Matching and scoring follow plain rules you can read in the code.
- **No outside connections.** Portwood makes no callouts, loads nothing from the web, and sends no telemetry. Your data stays in your org. The only exception is an optional email connector package (SendGrid or Resend), which is off unless you install and turn it on.
- **Fits the 10 free nonprofit licenses.** Portwood runs on Enterprise Edition features only, with no paid add-ons. Volunteers, attendees, and shift leads never need a Salesforce license.
- **Yours to change.** Unlocked packages with no namespace, under the Apache 2.0 license. Change anything you need.
- **Stands alone.** No dependency on NPSP, Nonprofit Cloud, or Volunteers for Salesforce, and it installs cleanly beside them. It pairs with [Portwood DocGen](https://github.com/Portwood-Global-Solutions/portwood-docgen) for waivers, letters, and certificates when you have it.

## Install

Install links will appear here with the first release, along with release notes on GitHub Releases.

| Package | What it adds |
| --- | --- |
| Portwood Workforce | The data model, services, the Portwood Console, record page components, reports, and in-app help |
| Portwood Workforce Portal | The volunteer portal (an Experience Cloud site with guest access and email sign-in links) |
| Portwood Workforce for DocGen | Optional: waivers, letters, and certificates through Portwood DocGen |
| Portwood Workforce Email Connectors | Optional and off by default: send email through SendGrid or Resend |

Requirements: Enterprise, Unlimited, or Developer Edition on Hyperforce, Summer '26 or later.

After you install, add one of Portwood's objects, Outgoing Provider Request (`PW_Provider_Outbox__c`), in Setup > Change Data Capture. Set up Portwood's Provider requests step walks you through it. Portwood uses Change Data Capture so that requests to a provider, and the event that tells Portwood an application came in (it starts auto-approve), are sent by the system, never by a person. It takes one of the objects your org can select for Change Data Capture (5 by default, more with the add-on); if all 5 are in use, free one first. The package does not select it for you, so an org with all 5 in use can still install. Until you add it, provider requests wait and go out once it is on; nothing leaves your org unless you connect a provider.

## Deploy from source

To try Portwood or work on it, deploy the code to a scratch org. The full walk-through, with a picture of every step, is in [Set up a Portwood Workforce development org](docs/how-to/set-up-a-development-org.md).

You need Git, Node.js 22 or later, the [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli), and a Dev Hub.

```bash
git clone https://github.com/Portwood-Global-Solutions/portwood-workforce.git
cd portwood-workforce
npm install
sf org login web --set-default-dev-hub --alias devhub
sf org create scratch --definition-file config/project-scratch-def.json --alias pwv-dev --duration-days 7 --set-default
sf project deploy start --target-org pwv-dev
sf org open --target-org pwv-dev
```

## Help

- [How-to articles](docs/how-to/README.md): every feature, step by step, with pictures. The same articles open inside Portwood from the help panel.
- [GitHub Discussions](../../discussions): questions and ideas.
- [GitHub Issues](../../issues): bug reports.
- [Portwood community](https://portwood.dev/community): the community shared with Portwood DocGen.

Support is from the community and best effort.

## Contributing

Contributions are welcome: code, docs, translations, testing, and bug reports. Read [CONTRIBUTING.md](CONTRIBUTING.md) to get started and the [Code of Conduct](CODE_OF_CONDUCT.md) before you join in. Report security problems privately as described in [SECURITY.md](SECURITY.md).

## License

Apache 2.0. See [LICENSE](LICENSE). The Portwood name and logo are trademarks of Portwood Global Solutions: forks may reuse the code but not ship under the Portwood name.

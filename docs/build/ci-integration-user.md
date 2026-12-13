# Set up the CI integration user

The Portwood Workforce CI workflows (`.github/workflows/checks.yml`, called by `ci.yml` and `merge-queue.yml`, and `nightly.yml`) sign in to the Dev Hub with a JWT. They read three GitHub secrets:

| Secret | What it holds |
| --- | --- |
| `SF_DEVHUB_JWT_KEY` | The private key (`server.key`) that matches the certificate on the app below |
| `SF_DEVHUB_USERNAME` | The username of the CI integration user |
| `SF_DEVHUB_CLIENT_ID` | The consumer key of the app below |

Until all three exist, pull request CI runs only the checks that need no org and notes that the org job was skipped. The merge queue fails, because it must always test in a fresh scratch org.

A Dev Hub admin does these steps by hand, once. No build agent does them. The user gets only what CI needs: it creates and deletes scratch orgs and builds package versions. It cannot change the Dev Hub.

## 1. Make the certificate and key

On your own computer, in a folder outside the repository:

```bash
openssl req -x509 -sha256 -nodes -days 365 -newkey rsa:2048 \
  -keyout server.key -out server.crt \
  -subj "/O=Portwood LLC/CN=Portwood Workforce CI"
```

- `server.crt` is the certificate. You upload it to the app in step 4.
- `server.key` is the private key. It becomes the `SF_DEVHUB_JWT_KEY` secret. Never commit it, never paste it into an issue or chat, and keep a copy only in your password manager.

## 2. Make the permission set for CI

In the Dev Hub, open **Setup > Permission Sets > New**.

- Label: `Portwood Workforce CI`. API name: `Portwood_Workforce_CI`.
- License: `Salesforce Limited Access - Free` if the Dev Hub has it, else `--None--`.

Then, in the permission set:

- **Object Settings > Scratch Org Infos**: Read, Create, Edit, Delete.
- **Object Settings > Active Scratch Orgs**: Read, Edit, Delete.
- **Object Settings > Namespace Registries**: Read.
- **System Permissions**: `Create and Update Second-Generation Packages` (the nightly rehearsal builds beta versions). Turn on nothing else.

## 3. Make the integration user

Open **Setup > Users > New User**.

- First name `Portwood`, last name `Workforce CI`. Use a team mailbox you control for the email; no person's name.
- Username: any unique username, for example one under your org's domain. This becomes the `SF_DEVHUB_USERNAME` secret.
- User license: `Salesforce Limited Access - Free` (profile `Limited Access User`), or, if the Dev Hub does not offer it, `Salesforce` with the `Minimum Access - Salesforce` profile.
- Leave every other permission off. Save, then assign the `Portwood Workforce CI` permission set.

The user never signs in with a password. Do not give it one you keep.

## 4. Make the app for the JWT sign-in

New Dev Hubs make an **External Client App**. If your org still allows new connected apps, the same settings apply there.

Open **Setup > External Client App Manager > New External Client App**.

- Name: `Portwood Workforce CI`. Contact email: the team mailbox. Distribution state: `Local`.
- **Enable OAuth**: on.
- Callback URL: `http://localhost:1717/OauthRedirect` (not used by JWT, but required).
- OAuth scopes: `Manage user data via APIs (api)` and `Perform requests at any time (refresh_token, offline_access)`.
- **Enable JWT Bearer Flow**: on. Upload `server.crt` from step 1.
- Turn off `Require Proof Key for Code Exchange (PKCE)` and `Require secret for Web Server Flow`; JWT does not use them.

Save. Then, on the app's **Policies** tab:

- Permitted users: `Admin approved users are pre-authorized`.
- Select permission sets: add `Portwood Workforce CI`.
- IP relaxation: `Relax IP restrictions` (GitHub runners have changing addresses).
- Refresh token policy: `Refresh token is valid until revoked`.

On the **Settings** tab, open **Consumer Key and Secret** and copy the consumer key. It becomes the `SF_DEVHUB_CLIENT_ID` secret. CI does not use the consumer secret.

New app settings can take a few minutes to apply.

## 5. Check the sign-in from your computer

```bash
sf org login jwt --client-id <consumer key> --jwt-key-file server.key \
  --username <integration username> --alias pw-ci-check
sf org list limits --target-org pw-ci-check | grep -i scratch
sf org logout --target-org pw-ci-check --no-prompt
```

The middle command shows `ActiveScratchOrgs` and `DailyScratchOrgs`. If the sign-in fails with `user hasn't approved this consumer`, check that the permission set is on the app's Policies tab and is assigned to the user.

## 6. Add the three GitHub secrets

In the repository, open **Settings > Secrets and variables > Actions > New repository secret** and add `SF_DEVHUB_JWT_KEY` (the whole of `server.key`, including the `BEGIN` and `END` lines), `SF_DEVHUB_USERNAME`, and `SF_DEVHUB_CLIENT_ID`.

Or, with the GitHub CLI, from the folder that holds the key:

```bash
gh secret set SF_DEVHUB_JWT_KEY < server.key
gh secret set SF_DEVHUB_USERNAME --body '<integration username>'
gh secret set SF_DEVHUB_CLIENT_ID --body '<consumer key>'
```

GitHub never passes these secrets to workflows run from forks, so outside contributors' pull requests skip the org job and the merge queue runs it.

## 7. Turn on the gates

- **Branch protection for `main`**: require the checks `checks / Format, lint, generators, docs, Code Analyzer` and `checks / Scratch org deploy, Apex tests, guest security, regression`, and turn on the merge queue. Both `ci.yml` and `merge-queue.yml` report these same names.
- **Nightly rehearsal**: when the packages exist in the Dev Hub, set the repository variable `PW_REHEARSAL_ENABLED` to `true` (**Settings > Secrets and variables > Actions > Variables**). For the NPSP and DocGen rehearsals, also set `PW_NPSP_VERSION_ID` and `PW_DOCGEN_VERSION_ID`.

## Rotate or revoke

- The certificate in step 1 lasts 365 days. Before it expires, make a new pair, upload the new `server.crt` to the app, and replace the `SF_DEVHUB_JWT_KEY` secret.
- If the key leaks: deactivate the integration user, remove the certificate from the app, then make a new pair and start again from step 1.
- Scratch orgs that CI leased are named `pw-ci-<run>-<attempt>` and last one day. CI deletes each one at the end of its run; anything left expires on its own.

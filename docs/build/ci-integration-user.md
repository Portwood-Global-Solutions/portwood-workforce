# Set up the CI integration user

The Portwood Workforce CI workflows (`.github/workflows/checks.yml`, called by `ci.yml` and `merge-queue.yml`; `nightly.yml`; and `devhub-smoke.yml`) sign in to the Dev Hub with a JWT. They read three **environment secrets** of the GitHub environment `devhub`. They are not repository secrets, and none should exist under that name:

| Secret | What it holds |
| --- | --- |
| `SF_DEVHUB_JWT_KEY` | The private key (`server.key`) that matches the certificate on the app below |
| `SF_DEVHUB_USERNAME` | The username of the CI integration user |
| `SF_DEVHUB_CLIENT_ID` | The consumer key of the app below |

The repository is public, so a pull request must never see these secrets. The `devhub` environment's deployment branch policy allows only `main` and `gh-readonly-queue/main/*` (the merge queue), and every job that signs in to the Dev Hub declares `environment: devhub` and runs only on `merge_group`, a `push` to `main`, `schedule`, or `workflow_dispatch` on `main`. There is no `pull_request_target` workflow. So:

- **A pull request runs the static checks only** (format, lint, generators, docs, Code Analyzer, the tool tests). The org job is skipped, and a short job says so in a notice. A pull request gets no org-backed regression run.
- **The merge queue runs the org job**: a fresh scratch org, deploy, every Apex test with the coverage gate, the guest security suite, then the regression scripts of the cards the change touches, then the full regression suite. The touched-card regression that used to run on pull requests runs here now.
- If the secrets are missing, the merge queue fails, because it must always test in a fresh scratch org.

A Dev Hub admin does these steps by hand, once. No build agent does them. The user gets only what CI needs: it creates and deletes scratch orgs. It cannot change the Dev Hub, and for now it cannot build package versions (see step 2).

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
- **System Permissions**: none. Do **not** add `Create and Update Second-Generation Packages` (CreatePackaging) for now: Salesforce makes it need near-admin permissions, which this user must not have. The nightly rehearsal's package-version step (`nightly.yml`, job `build`) therefore needs a different owner before `PW_REHEARSAL_ENABLED` is turned on; until then the rehearsal stays off.

## 3. Make the integration user

Open **Setup > Users > New User**.

- First name `Portwood`, last name `Workforce CI`. Use a team mailbox you control for the email; no person's name.
- Username: any unique username, for example one under your org's domain. This becomes the `SF_DEVHUB_USERNAME` secret.
- User license: `Salesforce Limited Access - Free` (profile `Limited Access User`), or, if the Dev Hub does not offer it, `Salesforce` with the `Minimum Access - Salesforce` profile.
- Leave every other permission off. Save, then assign the `Portwood Workforce CI` permission set.

The user never signs in with a password. Do not give it one you keep.

## 4. Make the app for the JWT sign-in

Use an **External Client App**. Creating new connected apps is turned off in this Dev Hub, so there is no connected app option.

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

## 6. Make the `devhub` environment and add the three secrets to it

1. In the repository, open **Settings > Environments > New environment**, name it `devhub`, and **Configure environment**.
2. **Deployment branches and tags**: choose **Selected branches and tags** and add two rules: `main` and `gh-readonly-queue/main/*`. Nothing else.
3. Under **Environment secrets**, add `SF_DEVHUB_JWT_KEY` (the whole of `server.key`, including the `BEGIN` and `END` lines), `SF_DEVHUB_USERNAME`, and `SF_DEVHUB_CLIENT_ID`.

Or, with the GitHub CLI, from the folder that holds the key (after making the environment and its branch rules as above):

```bash
gh secret set SF_DEVHUB_JWT_KEY --env devhub < server.key
gh secret set SF_DEVHUB_USERNAME --env devhub --body '<integration username>'
gh secret set SF_DEVHUB_CLIENT_ID --env devhub --body '<consumer key>'
```

Check that no repository secrets with these names are left (**Settings > Secrets and variables > Actions**); delete any you find. A job without `environment: devhub` then sees nothing, and a job with it cannot start from any other branch.

To prove the setup from GitHub once these workflows are on `main`, run **Actions > Portwood Workforce Dev Hub smoke test > Run workflow** on `main` (`.github/workflows/devhub-smoke.yml`). It signs in with the JWT, shows the scratch org limits, creates a 1-day scratch org, checks it answers a query, and always deletes it and signs out. It prints no key, username, session, or org Id.

## 7. Turn on the gates

- **Branch protection for `main`**: require the checks `checks / Format, lint, generators, docs, Code Analyzer` and `checks / Scratch org deploy, Apex tests, guest security, regression`, and turn on the merge queue. Both `ci.yml` and `merge-queue.yml` report these same names. On a pull request the org check is skipped, which GitHub counts as passing, so the pull request can enter the queue; in the queue it runs for real and must pass.
- **Nightly rehearsal**: when the packages exist in the Dev Hub and the package-version step has an owner with CreatePackaging (step 2), set the repository variable `PW_REHEARSAL_ENABLED` to `true` (**Settings > Secrets and variables > Actions > Variables**). For the NPSP and DocGen rehearsals, also set `PW_NPSP_VERSION_ID` and `PW_DOCGEN_VERSION_ID`.

## Rotate or revoke

- The certificate in step 1 lasts 365 days. Before it expires, make a new pair, upload the new `server.crt` to the app, and replace the `SF_DEVHUB_JWT_KEY` secret.
- If the key leaks: deactivate the integration user, remove the certificate from the app, then make a new pair and start again from step 1.
- Scratch orgs that CI leased are named `pw-ci-<run>-<attempt>` and last one day. CI deletes each one at the end of its run; anything left expires on its own.

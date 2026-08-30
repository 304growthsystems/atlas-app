# Controlled Pilot Hosted-Preview Operations

This is the operator runbook and deployment package for the private Atlas Controlled Pilot V1
release. It contains no credentials and authorizes no production or remote action.

## Environment Contract

| Requirement | Preview contract | Current classification |
| --- | --- | --- |
| Application host | Private nonproduction deployment of the exact release commit | Proven on Vercel Preview |
| Supabase | Dedicated nonproduction project with migration `202609120001` | Proven on linked preview project |
| Application origin | Canonical private `https://` origin in `APP_URL` | Proven with verified TLS |
| Public Supabase connection | Preview project HTTPS URL and publishable key | Configured in Preview only |
| Server database access | Service-role key available only to server runtime | Configured in Preview only |
| Auth redirects | Exact `<APP_URL>/auth/callback` allow-listed and verified | Proven for accepted deployment |
| Trusted intake | Exact `<APP_URL>/api/trusted-intake/website-leads` when enabled | Repository configurable; source data is pilot setup |
| Sites Studio | Fictional source identity and Ed25519 private key held outside Atlas | Human cross-product configuration gate |
| Notifications | `in_app_only`; no email or SMS provider | Already implemented and required |
| Scheduler/workers | None for Controlled Pilot V1 | Intentionally not required |
| Logging | Provider application logs with Atlas redaction invariants | Proven; manual review required |
| Monitoring | Provider or external check of `/api/health/preview` | Provider health check plus manual pilot watch |
| Recovery | Disposable reset or provider backup/restore selected before rehearsal | Disposable reset; rehearsed prior-commit app rollback |
| Domain/TLS | Private preview domain with verified TLS | Proven on exact deployment and stable alias |
| Incident owner | Named pilot incident lead | Configured; must be present during real pilot |
| Production readiness | Must remain explicitly false | Production-only and incomplete |

Set every variable in `.env.example` through the deployment provider's secret/configuration system.
Never commit values. Hosted preview requires `ATLAS_RELEASE_ENVIRONMENT=hosted-preview`, an exact
40-character `ATLAS_RELEASE_REVISION`, private access, verified TLS and Auth redirects, a supported
monitoring mode (`provider_healthcheck` or `external_healthcheck`), and a recovery policy
(`disposable_reset` or `provider_backup`). Map immutable provider revision metadata into
`ATLAS_PROVIDER_DEPLOYMENT_REVISION`; do not manually copy the configured release value into both.

## Repeatable Operator Commands

The fail-closed operator wrapper targets only `atlas-controlled-pilot-preview`, verifies this Atlas
worktree and release ancestry, captures provider output rather than echoing it, and rejects
production flags and linked database resets. Remote mutation commands additionally require the
non-secret session confirmation below:

```powershell
$env:ATLAS_HOSTED_PREVIEW_CONFIRMATION = 'atlas-controlled-pilot-preview'
```

Use these package commands from a clean committed worktree:

```powershell
npm.cmd run preview:preflight
npm.cmd run preview:env
npm.cmd run preview:provider-status
npm.cmd run preview:supabase:dry-run -- --project-ref <preview-project-ref>
npm.cmd run preview:supabase:apply -- --project-ref <preview-project-ref>
npm.cmd run preview:vercel:link
npm.cmd run preview:vercel:deploy
npm.cmd run preview:health -- --url https://<protected-preview-host>
npm.cmd run preview:evidence
npm.cmd run test:acceptance:hosted-preview
```

`preview:vercel:deploy` creates a bounded temporary detached worktree at the fixed release commit and
deploys that exact tree as Preview; it never passes `--prod`. If protection automation is approved,
provide its bypass value only as transient `ATLAS_PREVIEW_BYPASS_SECRET`. The health command sends it
as a request header and never prints it. Configure Vercel Preview variables through the provider UI
or supported interactive CLI using the names from `preview:env`; do not pass secret values as command
arguments.

Rollback rehearsal is a new Preview deployment of an exact recorded prior commit, never a down
migration or production rollback:

```powershell
npm.cmd run preview:rollback -- --commit <exact-prior-commit>
```

## Deployment Package

Run only after the preview application and Supabase credentials are explicitly authorized:

```powershell
git checkout <approved-release-commit>
npm.cmd ci
npm.cmd run lint
npx.cmd tsc --noEmit --incremental false
npm.cmd test
npm.cmd run build
npx.cmd supabase link --project-ref <preview-project-ref>
npx.cmd supabase db push --linked --dry-run
npx.cmd supabase db push --linked
```

Then deploy that same commit through the selected private preview provider. Do not reuse a production
project, domain, Auth allow-list, service-role secret, or Sites Studio private key. Record the
provider deployment revision and confirm it exactly matches `ATLAS_RELEASE_REVISION`.

Verify, from inside the private access boundary:

```text
GET https://<private-preview-host>/api/health/preview
```

An accepted response is HTTP 200 with only `status=ready`, the fixed release identifier,
`environment=hosted_preview`, `notificationDelivery=in_app_only`, and `productionReady=false`.
HTTP 503 is a release block. The endpoint intentionally withholds individual check failures and
configuration values.

## Pilot Rehearsal

Use only uniquely namespaced fictional identities and records. Run the accepted 29-step pilot from
managed-Client provisioning through trusted intake, Sales, Won onboarding, Request collaboration,
recurring delivery, reporting, notifications, and delegated-access revocation. Preserve immutable
history and prove bounded Auth, database, operation, and Storage cleanup. Do not grant Direct Mail,
claim email/SMS delivery, or substitute direct SQL for operator steps.

Rehearse these failures before any real Client: expired/reused/wrong-identity invitation; revoked
assignment; disabled source; stale routing owner; exact and changed intake replay; invalid signature;
wrong selected Organization; stale and concurrent Opportunity transitions; Request replay/conflict;
stale onboarding; notification read/dismiss; report finalization replay; and health endpoint 503
during safely simulated service unavailability. A failure is accepted only when it is coarsened,
creates no partial or duplicate business evidence, and exposes no identifier, SQLSTATE, provider
detail, key, signature, or secret.

The accepted protected target is `https://atlas-controlled-pilot-preview-pilot.vercel.app`, bound to
the exact deployment recorded in `HOSTED_PREVIEW_RELEASE_PACKET.md`. Before another rehearsal, verify
the alias binding and health response rather than assuming either remains current. The hosted
acceptance launcher requires exact local project confirmation and the linked preview database; it
rejects other targets. Supply an approved provider bypass only transiently, remove it immediately
after the run, and prove the revoked value no longer reaches the application.

## Health And Incidents

1. Check the provider deployment revision and private-access status.
2. Check `/api/health/preview`; HTTP 503 blocks pilot operations.
3. Check the Supabase migration inventory includes `202609120001` and rerun the service-role release
   contract through the server readiness probe. Do not paste keys into a browser or ticket.
4. Inspect trusted-intake failures by safe category and source fingerprint only. Never log request
   bodies, contact content, signatures, public/private key material, integration headers, UUIDs,
   operation IDs, SQL errors, or service-role failures.
5. Repair a stale routing owner through trusted-source provisioning. Disable a compromised source
   through its authoritative platform command before investigating delivery.
6. Revoke a managed assignment or relationship through Atlas and verify delegated access fails
   immediately. Revoke an active invitation through its authoritative command.
7. The named `ATLAS_PREVIEW_INCIDENT_OWNER` owns triage, fixture containment, operator communication,
   evidence capture, and the go/no-go decision during the pilot.

## Rollback

Stop new pilot activity and disable the fictional trusted source first. Roll the application back
to the last recorded private-preview revision through the hosting provider. Atlas migrations are
forward-only; do not improvise down migrations. For `disposable_reset`, delete only the uniquely
namespaced fictional fixture and recreate the dedicated preview database from the approved prior
migration set. For `provider_backup`, restore the recorded preview backup after confirming the
target is nonproduction. Never run a reset against a linked project without explicit target
verification and authorization.

The accepted rehearsal deployed exact prior commit
`a522c33af011fbef4a9b5047025aa3dee6afb968` as a separate protected Preview. It intentionally did
not move the stable pilot alias. During an incident, stop new activity, preserve safe evidence, and
deploy the selected recorded prior commit with `preview:rollback`; move the alias only after the
incident owner verifies private access, exact revision, schema compatibility, and HTTP 200 health.

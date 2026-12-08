# Shared approval implementation plan

## Recommendation

Implement FP-10 only after Nino accepts [ADR-0012](../decisions/0012-authenticated-shared-approval-service.md), a lifecycle/incident ADR, and a chosen provider/project. Build a small authenticated proposal service first. Do not fold it into local v1, Calendar, personal sync, Share intake, AI, or notifications.

## Proposed slices and ownership

| Slice | Forward paths — all unimplemented | Exit |
| --- | --- | --- |
| 0: decisions and threat model | `decisions/0012-*`, future lifecycle ADR, threat model | Accepted authority, data classes, recovery and incident rules. |
| 1: service foundation | `server/supabase/migrations/*`, `server/supabase/tests/*`, `server/src/auth/*` | Auth, families/memberships, grants/RLS, deny tests. |
| 2: immutable approval | `server/src/proposals/*`, transaction/RPC, `server/src/audit/*` | Exact stored proposal, locked decision, current-version update, idempotency. |
| 3: native client | `ios/Minder/Minder/SharedApproval/*`, `ios/Minder/MinderTests/*`, `ios/Minder/MinderUITests/*` | Sign-in, invitation, compare, approve/decline, conflict and offline copy. |
| 4: lifecycle and release | `server/src/export/*`, `server/src/deletion/*`, runbook and deployment configuration | Export/deletion/recovery rehearsal, operator access drill, two-person physical acceptance. |

The current `ios/Minder/` local SwiftData store remains local until a separately reviewed migration design exists. No future service record may contain raw Calendar payloads or EventKit identifiers.

## Server contract

Use [the OpenAPI contract](shared-approval-api.openapi.yaml) as the public boundary. The database needs separate family, membership, invite, activity-current-version, proposal, proposal-decision, idempotency-result, deletion-request, export-request, and audit-event tables. Use UUIDs, membership/current-version numbers, immutable proposal patches, and typed allow-listed fields.

For Supabase: enable RLS on every exposed table; revoke default client grants; grant only required operations; derive actor from `auth.uid()`; use `USING` and `WITH CHECK`; keep service-role credentials server-side. Approval is one transaction/RPC that locks proposal and current version, rechecks authorization, writes the terminal decision, appends audit, and creates the next current version. Do not use a SECURITY DEFINER function as a permission-error shortcut; if one is necessary, make its authorization, search path, and grants explicit and test them.

## Migration and rollback

1. Create a disposable local project and declarative/imperative migration workflow only after provider selection.
2. Add tables additively with no access grants, then RLS and deny-first tests, then the minimal client grants and policies in the same migration.
3. Backfill nothing from local v1 automatically. A future explicit export/import preview maps only source-safe reviewed fields and preserves original IDs/provenance.
4. Deploy schema before API/native clients; use feature flags that fail closed when service configuration is absent.
5. Roll back clients by disabling the feature; do not drop data. Forward migration corrects schema. Restore only from an accepted backup/recovery plan.

## Deterministic test matrix

| Area | Required tests |
| --- | --- |
| Auth and membership | unauthenticated denied; cross-family denied; invite expiry/single-use; leave/remove; owner transfer/deletion guard; recovery does not restore membership. |
| Authorization | every table and RPC allow/deny for owner, editor, removed member, other family, anon; client actor/role ignored; RLS grants/policies tested together. |
| Proposal | exact activity ID, stored patch, no Calendar/raw fields, expiry, withdraw, decline unchanged, approval applies once, non-current base conflict. |
| Concurrency | approve/decline race, two approvals, same idempotency key retry, key/digest mismatch, timeout reconciliation, out-of-order response. |
| Lifecycle | export authorization/content boundary, deletion pending/complete/failure state, backup recovery rehearsal, revocation limitations, incident-access expiry/audit. |
| Native and human | Dynamic Type, VoiceOver, clear role/state/error copy; two named people with separate accounts invite/accept/propose/approve/decline/remove/export/delete on physical devices. |

## Deployment prerequisites and Nino approvals

Before any external change, Nino must explicitly approve: ADR-0012; a lifecycle/retention/deletion/incident-access ADR with real values; provider selection and current primary-source review; a provider project/account and region; authentication method and recovery; data processing/privacy copy; cost and support ownership; production deployment; TestFlight scope; and two-person pilot identity/consent. Creating accounts, secrets, provider projects, migrations, deployments, or sending invitations is out of scope until those distinct approvals exist.

## Internal references and primary sources

- `(a path in the author's private workspace)`: publishable-key client relying on RLS.
- `(a path in the author's private workspace)`: server session client and carefully isolated admin client.
- `(a path in the author's private workspace)`: transaction/row-lock approval shape with actor re-derivation.
- [Supabase Auth](https://supabase.com/docs/guides/auth) and [RLS](https://supabase.com/docs/guides/database/postgres/row-level-security), checked 2026-08-28.
- [Apple CloudKit sharing](https://developer.apple.com/documentation/cloudkit/sharing-cloudkit-data-with-other-icloud-users), checked 2026-08-28.

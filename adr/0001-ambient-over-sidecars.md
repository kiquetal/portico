# ADR-0001 — Istio ambient over sidecars

**Status:** accepted (2026-12-11)
**Context:** the platform needs mTLS and L7 routing for every onboarded service,
on a single-node lab cluster, with an onboarding path a team can follow without
reading a mesh tutorial.

## Decision

Use Istio in **ambient mode**: `ztunnel` per node for L4 mTLS, **Gateway API** for
north-south, and no sidecars. L7 policy lives at the shared Gateway.

## Why

- Onboarding becomes a **namespace label** (`istio.io/dataplane-mode: ambient`)
  instead of sidecar injection — a smaller contract for teams, which is the whole
  product here.
- No per-pod proxy: less memory, fewer upgrades, fewer crashloops. On a lab node,
  that is the difference between running and not running.
- The Gateway already does L7 (it is a full Envoy), so path routing, canary
  weights and ext_authz have a home without waypoints.

## What we gave up

- **No sidecar = no per-pod Envoy**, so anything that needs a pod-local proxy
  (custom filters, per-pod TLS origination) is gone.
- **ztunnel only speaks istiod's CA** — SPIRE cannot be the mesh CA (ADR-0005).
- L7 policy between pods requires a waypoint, which we deliberately do not run.
  East-west authorization therefore leans on `AuthorizationPolicy` over SPIRE/
  istiod identities, not on request-level rules.
- `DestinationRule` TLS origination is **ignored by ztunnel** (tested in
  `enodia-arch/ambient-k8s`, Istio 1.32, 2026-11-24): pods must do TLS themselves.
  That is a real limitation, documented rather than discovered later.

## Alternatives rejected

- **Sidecars.** Better per-pod control, worse onboarding contract, more memory and
  far more failure modes on one node.
- **Ambient + waypoint per team.** Cleaner L7 story, but it adds an Envoy per
  namespace to operate — the thing ambient was supposed to reduce.
- **No mesh, NetworkPolicy only.** Loses mTLS identity entirely.

## Consequences

Every doc must distinguish **north-south** (Gateway, L7, authenticated) from
**east-west** (ztunnel, L4, mTLS identity only). Conflating them is the most
likely way this design gets misrepresented.

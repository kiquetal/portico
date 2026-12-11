# ADR-0003 — Authorization at the Gateway, no waypoints in v1

**Status:** accepted (2026-12-11) — optional for v1, revisit at v2
**Context:** object-level policy (BOLA/IDOR) needs an L7 decision point that knows
who is calling and what they are asking for.

## Decision

Enforce at the **shared ingress Gateway** with a single `extensionProvider`
pointing at Nomos. Do not deploy waypoints in v1.

## Why

- The Gateway is already a full Envoy: one place to operate, one place to debug,
  one place where the policy decision is logged.
- `enodia-arch/ambient-k8s` already proves the Gateway does the L7 work needed
  (`HTTPRoute` path matching, `URLRewrite`, egress TLS origination) with no
  waypoint, and `ztunnel` is L4 only. Adding a waypoint would move Envoy from
  "one per cluster" to "one per namespace" and buy nothing yet.
- The same `extensionProvider` shape is already used by `nomos` +
  `istio-testing-ext-authz`, so this is assembly, not invention.

## What we gave up

- **East-west coverage.** ext_authz at the Gateway protects north-south only. A
  pod calling another pod bypasses it. East-west relies on mTLS identity plus
  `AuthorizationPolicy`. Any claim of "all traffic is authorized" would be false.
- **Per-namespace policy isolation.** One gateway means one policy evaluation path;
  a Nomos outage is an ingress outage for every onboarded service.
- Latency: one extra hop per request. Acceptable now; measure before arguing.

## Prerequisites (must be true, not assumed)

1. `ext_authz` in **ambient at the Gateway** actually works on the installed Istio
   version — verify in week 4, before writing the RFC's conclusion.
2. Nomos' datastore fits the node budget. If Neo4j is required (+1 GB), run Nomos
   on the host for the demo and say so.
3. Deny must be explicit: `RequestAuthentication` alone validates but never blocks.
   An `AuthorizationPolicy` with `action: DENY` (or a default-deny ALLOW) is what
   makes a bad token fail.

## Alternatives rejected

- **Waypoint per namespace.** Better isolation, another Envoy to operate, and no
  proven need at this scale.
- **In-app authorization libraries.** Every service reimplements ownership checks,
  which is exactly the bug class Nomos exists to remove.
- **OPA/Gatekeeper at admission time.** Admission validates manifests, not requests
  — wrong layer for BOLA.

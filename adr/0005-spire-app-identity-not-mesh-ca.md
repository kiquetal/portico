# ADR-0005 — SPIRE for application identity, not as the mesh CA

**Status:** accepted (2026-12-11)
**Context:** SPIRE is already in the stack (`spire-on-minikube`, `proteus-oss` with
a custom ECS attestor). The question is whether it should also issue the
certificates ztunnel presents.

## Decision

In v1 SPIRE issues **application** identity only: a JWT-SVID fetched over the
workload API and exchanged at Keycloak for an OIDC access token. Transport (mTLS)
identity stays with istiod.

## Why

- It is the part that carries the claim: workloads hold **no static credential**.
  They present an SVID, exchange it for a scoped token that expires in minutes.
- It already works. `spire-on-minikube` has the SPIFFE IdP, the trust bundle
  wiring and the token-exchange curl. This is reuse, not research.
- Making SPIRE the mesh CA is **not possible natively in ambient**: ztunnel is one
  proxy per node serving many pods, so it would have to attest each pod on the
  node's behalf — Istio issue #42339 states exactly this requirement.

## What we gave up

- **Two identifiers per workload**: `spiffe://cluster.local/...` (transport) and
  `spiffe://<trust-domain>/...` (application). Policies must not mix them. This is
  documented in `docs/identity.md` rather than hidden.
- **The stronger claim** — "one identity end to end, from certificate to token" —
  which would require the istio-csr path below.
- The Keycloak SPIFFE provider is a **preview** feature. Any production claim must
  be qualified, and the RFC must say so.

## The path not taken (write it down, don't attempt it)

`istio-csr` (cert-manager) with SPIRE as the upstream issuer, plus
`--ca-trusted-node-accounts istio-system/ztunnel` so ztunnel may request
certificates on behalf of pods. Supported since istio-csr v0.12.

Cost: cert-manager + istio-csr + an issuer chain + bundle rotation across all of
it, roughly a day, plus one more moving part on a single-node lab. It buys trust
domain alignment and a cleaner narrative; it buys nothing for the demo. Revisit
only if a security review asks for it.

## Alternatives rejected

- **Forked ztunnel with SPIRE support** (Cilium fork). Not defensible in an RFC.
- **Keep static client secrets** in Keycloak clients. Contradicts the entire point.

## Consequences

- `ClusterSPIFFEID` becomes part of the onboarding template, so identity is granted
  by PR like everything else.
- The Gateway keeps using the SPIRE bundle for workloads it verifies, as in
  `GatewaySpire.md`; that work survives because the Gateway is a standalone Envoy
  Deployment, not a meshed workload.

# Portico

**A service joins the mesh by opening a pull request.**

Portico is the paved road into the Tigo API platform: a team writes one small
YAML file, CI validates it, and the platform gives their service back a SPIFFE
identity, mTLS, a route, an optional login and an authorization hook — without a
ticket, without a meeting, and without anyone paging the platform owner.

> Naming: **portico** outside (portfolio, blog, interviews — one word, no
> collision in the identity/mesh space), deliberately boring names inside
> (`platform/` and `services/`), because a colleague should not have to decode a
> metaphor before opening a PR.

## The contract

A team writes `services/<name>.yaml` in the services repo:

```yaml
kind: ServiceOnboarding
spec:
  team: payments
  namespace: payments
  port: 8080
  auth:
    human: oidc            # oidc | none
    realm: platform
  slo:
    availability: "99.9"
    latencyP99Ms: 250
  rollout:
    canary: true
    steps: [10, 50, 100]
```

Merging it produces, in the cluster:

| resource | what it gives the team |
| --- | --- |
| `Namespace` + ambient label | the service is in the mesh, mTLS from the first packet |
| `ClusterSPIFFEID` | a SPIFFE identity, no static credential |
| `Service` + `HTTPRoute` | a route on the shared Gateway, by host and path |
| `Deployment`/`ServiceAccount` (or their own) | the workload runs as a named identity |
| `oauth2-proxy` Deployment + Secret + `HTTPRoute` split | a login, if `auth.human: oidc` |
| `RequestAuthentication` + `AuthorizationPolicy` | tokens validated, audience enforced |
| `ServiceMonitor`/`PrometheusRule` (later) | the SLO is measured, not claimed |

Rollback is `git revert`. Audit is `git log`. There is no imperative path.

## Why this is not another PoC

Everything here already exists in some form: `enodia-arch` (Gateway API + ambient
front door), `nomos` (graph authorization via ext_authz), `spire-on-minikube`
(JWT-SVID → Keycloak token exchange), `go-idp-caller` (multi-IdP JWKS),
`proteus-oss` (SPIRE on ECS Fargate). Portico is the assembly, and the assembly is
the point: the value is that a team gets all of it by opening a PR.

What makes it readable as staff-level work is deliberately **not** the stack:

- an RFC with the alternatives that were rejected and why;
- **≥3 real teams** onboarded, counted, with their names on it;
- onboarding lead time measured before and after;
- a postmortem of a failure the platform caused;
- ADRs that survive being read by someone who disagrees.

## Repository layout

```
portico/
├── README.md              ← this file: what it is, the contract
├── PLAN.md                ← five weeks, component budget, cut lines
├── docs/
│   ├── identity.md        ← two identity planes; SPIRE → Keycloak exchange
│   ├── authn.md           ← oauth2-proxy placement A1/A2, gotchas, alternatives
│   ├── onboarding.md      ← what the PR generates, what the team owns
│   └── metrics.md         ← the four numbers and how each is measured
└── adr/
    ├── 0001-ambient-over-sidecars.md
    ├── 0002-flux-over-argocd.md
    ├── 0003-edge-authz-no-waypoints.md
    ├── 0004-oauth2-proxy-per-service.md
    └── 0005-spire-app-identity-not-mesh-ca.md
```

## Status

| phase | state |
| --- | --- |
| plan, decisions, ADRs | **done** (2026-12-11) |
| cluster + ambient + one service | not started |
| SPIRE identity + token exchange | not started |
| PR → cluster path (Flux) | not started |
| authn (oauth2-proxy) + Nomos | not started |

## Non-goals for v1

- A Backstage UI. The PR *is* the interface until teams ask for more.
- Prometheus/Grafana. A `curl` and an `istioctl` dump are the evidence.
- SPIRE as the mesh CA. ztunnel only speaks istiod's CA (see ADR-0005).
- Multi-cluster, multi-region, or anything with "federated" in the name.

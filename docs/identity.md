# Identity — two planes, deliberately kept apart

Portico has **two** identities per workload. That is a decision, not an accident,
and this document exists so nobody "fixes" it later without understanding it.

| plane | issuer | identifier | used for |
| --- | --- | --- | --- |
| **transport** | istiod (ambient CA) | `spiffe://cluster.local/ns/<ns>/sa/<sa>` | mTLS, `AuthorizationPolicy source.principals` |
| **application** | SPIRE | `spiffe://<trust-domain>/ns/<ns>/sa/<sa>` | JWT-SVID → Keycloak exchange → bearer token |

Two different strings for the same pod. **No policy may mix them.** If a rule
matches `source.principals`, it sees the istiod ID; if it reads a token `sub`, it
sees the SPIRE ID.

## Why ztunnel cannot use SPIRE (yet)

In sidecar mode each pod's Envoy fetches certificates from the local SPIRE agent
over SDS — `ISTIO_META_WORKLOAD_SOCKET_PATH` plus a trust-bundle mount. That is
what `spire-on-minikube/GatewaySpire.md` does.

In ambient there is no sidecar. `ztunnel` is **one proxy per node** serving many
pods, so it would have to attest each pod on the node's behalf and impersonate it
toward SPIRE. Istio's tracking issue (#42339) says exactly that. Today ztunnel
speaks one CA: istiod's.

Options, ranked by cost:

1. **Accept two planes** (v1). Zero extra components, one paragraph of honesty.
2. **istio-csr + cert-manager**, SPIRE as upstream issuer, with
   `--ca-trusted-node-accounts istio-system/ztunnel` so ztunnel can request certs
   on behalf of pods. Supported since istio-csr v0.12. Costs cert-manager +
   istio-csr + an issuer chain + bundle rotation, i.e. about a day and one more
   thing to break. Not in v1 — see ADR-0005.
3. **Forked ztunnel with SPIRE support.** Not something to put in an RFC.

## The workload path (application identity)

```
pod ──UDS /run/spire/sockets/agent.sock──► spire-agent
                                            └─► JWT-SVID (minutes)

pod ──POST /token (RFC 8693 token exchange)──► Keycloak
        grant_type=urn:ietf:params:oauth:grant-type:token-exchange
        subject_token=<JWT-SVID>
        subject_token_type=urn:ietf:params:oauth:token-type:jwt
        subject_issuer=spire
                                            └─► access token, sub = SPIFFE ID
```

Keycloak validates the SVID against the **SPIFFE identity provider**, which points
at SPIRE's OIDC discovery provider and trusts the SPIRE CA via
`KC_TRUSTSTORE_PATHS` (PEM, note: the Helm chart publishes the bundle as JSON —
convert it first).

Prerequisites that are easy to miss:

- `KC_FEATURES=token-exchange,admin-fine-grained-authz` — **both**, or the
  Permissions tab is absent and the exchange is silently impossible;
- `subject_issuer` must equal the IdP **alias** exactly (`spire`, not `SPIRE`);
- the JWT-SVID `aud` must match what the IdP expects — take it from the discovery
  document, never by guessing;
- this is a **preview** feature. Say so, do not imply production support.

The resulting token's `sub` is the SPIFFE ID, which is why Nomos can treat a
workload exactly like a human principal.

## The human path

Authorization code + PKCE through `oauth2-proxy`, session in an encrypted cookie.
See `docs/authn.md`. Both planes converge on the same thing at the Gateway: a JWT
with `sub`, `aud`, `scope`.

## Issuing identity from Git (the onboarding hook)

```yaml
kind: ClusterSPIFFEID
spec:
  spiffeIDTemplate: "spiffe://example.org/ns/{{.PodMeta.Namespace}}/sa/{{.PodMeta.ServiceAccount}}"
  podSelector:
    matchLabels: { portico.io/onboarded: "true" }
```

This is the piece that makes identity self-service: the same PR that onboards a
service also grants its identity, and no `spire-server entry create` is run by a
human.

## What breaks when moving from sidecars to ambient

| sidecar-era setting | under ambient |
| --- | --- |
| `ISTIO_META_WORKLOAD_SOCKET_PATH` on app pods | dead — no sidecar to read it |
| `spire-bundle` mount + `caCertificatesPem` on app pods | dead — ztunnel owns the certs |
| same on the **ingress Gateway** | still works — the Gateway is a standalone Envoy Deployment |
| never label the Gateway's namespace `dataplane-mode: ambient` | otherwise the Gateway itself becomes a meshed workload |

## Resource notes

SPIRE server + agent ≈ 200–300 MB. Keycloak is the expensive half (1.0–1.5 GB)
and the slowest to start (~60–90 s). On a single node, give the cluster 8 GB or
one of the two will be OOM-killed mid-demo.

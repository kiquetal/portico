# Portico — plan

Five weeks of evenings, one heavy component per week, and every component must
produce evidence a reviewer would actually look at. If a component cannot answer
"what number does this prove?", it does not enter v1.

## The component budget (this is the real constraint)

Single-node minikube, docker driver. Estimates, deliberately generous:

| component | RAM (approx) | in v1? |
| --- | --- | --- |
| k8s control plane (apiserver, etcd, kubelet) | 1.0–1.5 GB | forced |
| istiod + ztunnel (ambient) | 0.5–1.0 GB | yes |
| Gateway (Envoy) + cloudflared | 0.2–0.3 GB | yes |
| SPIRE server + agent (DaemonSet) | 0.2–0.3 GB | yes |
| Flux (source + kustomize + notification) | 0.3–0.6 GB | yes |
| **Keycloak** | **1.0–1.5 GB** | **yes, from week 3** |
| Postgres for Keycloak | 0.2 GB | yes (or H2, and say so) |
| **oauth2-proxy** | **0.05–0.15 GB** | **yes, from week 4** |
| **Nomos + datastore** | 0.3 GB, or **1.3 GB with Neo4j** | week 5, host-fallback allowed |
| Prometheus + Grafana | 0.5–0.7 GB | **no** |
| Redis (oauth2-proxy session store) | 0.05 GB | **no** (single replica in v1) |

**Totals:** ~4.6–5.6 GB without Neo4j; 6–7 GB with it. Start the cluster with:

```bash
minikube start -p portico --memory=8g --cpus=4 --driver=docker
```

At 8 GB total the stack fits, but only if nothing else is running. Every pod gets
explicit `resources.requests.memory`; an unbounded Prometheus is what kills
Keycloak, which is why Prometheus is not invited.

## Weekly sequence

Each week adds exactly one heavy thing and ends with a *runnable proof*.

### Week 1 — ambient + one service
- New profile, Istio ambient (`ztunnel` + Gateway API), no sidecars.
- One deployment, meshed by namespace label, reached through the Gateway.
- **Proof:** `istioctl`/ztunnel output showing HBONE between two pods; the
  namespace has `istio.io/dataplane-mode: ambient` and **no** sidecar containers.
- CKA muscle: cluster bring-up, kubelet/component debugging.
- CKS muscle: `kube-bench` baseline, apiserver audit policy on.

### Week 2 — SPIRE (application identity only)
- SPIRE server + agent DaemonSet, `spire-controller-manager` for `ClusterSPIFFEID`.
- Socket mounted into one workload.
- **Proof:** `spire-agent api fetch jwt` returns a JWT-SVID; decoded `sub` is a
  SPIFFE ID; the pod holds no client secret.
- Explicitly **not** in scope: ztunnel getting certs from SPIRE (ADR-0005).
- CKA/CKS muscle: ServiceAccounts, RBAC, secret-free workloads, cert expiry drill.

### Week 3 — Keycloak + token exchange
- Keycloak (Quarkus image), realm imported from JSON (`--import-realm`), Postgres.
- SPIFFE IdP enabled (`KC_FEATURES=preview`), trusting the SPIRE bundle (PEM).
- Token exchange enabled: `--features=token-exchange,admin-fine-grained-authz`.
- **Proof:** `curl … /token` with `subject_token=<JWT-SVID>` returns an access
  token whose `sub` is the SPIFFE ID. Decode it and paste the claims into the doc.
- CKS muscle: secrets handling, NetworkPolicy default-deny, audit of 401 vs 403.

### Week 4 — Flux + the PR path (+ oauth2-proxy)
- Flux watching the services repo; `services/*.yaml` → resources.
- oauth2-proxy generated per service (pattern A1), Keycloak as the OIDC provider.
- **Proof:** two dummy services onboarded by PR only; `git revert` removes one;
  browser login works, `curl` without a token gets `401` not a redirect.
- CKA muscle: RBAC per team, CRDs, debugging a stuck `Kustomization`.
- CKS muscle: admission control (no `latest`, no unsigned images), image verification.

### Week 5 — Nomos at the Gateway (optional) + the write-up
- `extensionProvider` for ext_authz on the Gateway; one ownership rule enforced.
- **This is authorization, not login.** Login was closed in week 4 and does not
  involve `ext_authz` at all (see `docs/authn.md`).
- **Proof:** a BOLA-shaped request is **blocked** (403 from Nomos), the legitimate
  one returns 200.
- Write-up: RFC body, the four numbers, the ADR set, a 3-minute demo video.
- CKA muscle: etcd snapshot/restore drill; one cluster upgrade.

## The cut list (in this order)

When a week overruns — and one will — cut from the top:

1. **Prometheus/Grafana** → replace with `curl` + `istioctl` output as evidence.
2. **The second and third dummy services** → one service is enough to prove the
   path; three is only for adoption optics, which a real team beats.
3. **oauth2-proxy** → Cloudflare Access covers the console with zero pods. (Not
   first: it was kept deliberately, see ADR-0004.)
4. **Nomos** → keep the ext_authz *hook* with a stub that returns 200/403, so the
   architecture is still visible and the datastore question is deferred.
5. **SPIRE** → last resort. Without it the story loses "no static credentials",
   which is one of the strongest claims, so cutting it is a real loss.

**Never cut:** the RFC, the PR-driven onboarding, one real workload, the numbers.

## Definition of done

Portico is done when all of these are true, not when the demo works:

- [ ] A team that is not me has a service in the mesh, onboarded by PR.
- [ ] Onboarding lead time measured before/after, in minutes.
- [ ] One unauthorized request blocked by policy, with the log line saved.
- [ ] One `git revert` documented as a rollback, with the diff.
- [ ] A failure I caused, written up honestly (outage, expired cert, bad rollout).
- [ ] The RFC published with its rejected alternatives.
- [ ] Every ADR has a "cost / what we gave up" section, not just a decision.

## Risks and their mitigations

| risk | mitigation |
| --- | --- |
| Keycloak OOM on a small node | start with 8 GB, requests on everything, no Prometheus |
| Nomos needs Neo4j (+1 GB) | run Nomos on the host, point ext_authz at `host.minikube.internal`, say so |
| One-node reconciler churn looks like bad manifests | one heavy component per week; `kubectl get events -A --sort-by=.lastTimestamp` first |
| Demo fails live | record the video in week 5, before the meeting |
| Scope creep back to "just add Prometheus" | this table is the answer |
| The project becomes a PoC again | adopters or it did not happen |

## Open questions

1. Does Nomos' datastore fit the node budget? (fallback above)
2. Which real team is the pilot, and what is their current onboarding time?
   Without this number the whole "before/after" claim is unfalsifiable.
3. Is Nomos in v1 at all? It is the only `ext_authz` consumer and it is fully
   independent of the login work — drop it and the platform still has identity,
   mTLS, routes and a login. Decide after week 4, not before.
4. Only if A2 is ever attempted: two `extensionProvider` consumers (oauth2-proxy
   as authenticator + Nomos as authorizer) is one more than Istio makes pleasant.
   That question is out of scope for v1.
5. Cloudflare Access for the console (zero pods) versus oauth2-proxy — pick one
   for the demo, document the other as the alternative.

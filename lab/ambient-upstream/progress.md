# Progress — ambient-upstream lab

Tick a box only when the acceptance check for it passes (`scripts/check.sh`).
Commit each exercise on its own, message `exercise(N): <what you proved>`.

## Provided (done by the scaffold)

- [ ] Cluster up: minikube profile `ambient-lab`, Gateway API CRDs, Istio ambient
- [ ] `ambient-lab` namespace is ambient, `hello` pod has no sidecar
- [ ] `cloudflared` deployed, tunnel shows HEALTHY in the Cloudflare dashboard

## Exercises (yours)

- [ ] 1. `Gateway` named `lab` in `lab-ingress` (`exercises/01-gateway.yaml`)
- [ ] 2. `HTTPRoute` `/` -> `hello` (`exercises/02-httproutes.yaml`)
- [ ] 3. `ServiceEntry` for the external upstream (`exercises/03-serviceentry.yaml`)
- [ ] 4. `DestinationRule` TLS origination to the upstream (`exercises/04-destinationrule.yaml`)
- [ ] 5. `HTTPRoute` `/api` -> the ServiceEntry, prefix stripped, Host rewritten (`exercises/05-api-route.yaml`)
- [ ] 6. Same checks pass through the Cloudflare hostname, not just port-forward

## Notes / what broke

<!-- one line per surprise: symptom -> cause -> fix -->

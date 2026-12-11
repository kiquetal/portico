# ADR-0002 — Flux over Argo CD

**Status:** accepted (2026-12-11), with a known org risk
**Context:** the platform needs a GitOps controller to turn `services/*.yaml` in a
repo into resources in the cluster. Coworkers already run Argo CD elsewhere.

## Decision

Use **Flux** (source + kustomize + notification controllers) inside the cluster,
pulling from the services repo. Keep the generated manifests **engine-neutral**
(plain YAML + Kustomize) so the controller can be swapped.

## Why

- No API server or UI to secure or patch; the platform stays code-only.
- Smaller controller footprint on a single-node lab.
- Composable: only three controllers are installed, not a suite.
- `notification-controller` already speaks GitHub: commit statuses and PR comments
  (`Synced`, `ReconciliationSucceeded`), so teams get feedback without a UI.

## What we gave up

- **`ApplicationSet` has no Flux equivalent.** Argo CD's per-file fan-out is the
  feature this design leans on. The mitigation is to remove the need: the scaffold
  (`make new-service`) emits the service config **and** its `Kustomization`, so
  nothing is generated dynamically.
- **Thinner health assessment.** "Applied" is not "Healthy". `flux get
  kustomizations` plus kustomize-controller conditions cover what is needed, but
  it is less informative than Argo's resource tree.
- **A second GitOps engine in the org.** This is the real cost, and it is not
  technical. Without a stated reason, the story becomes "added another tool", and
  adoption dies at the first team that asks "why isn't this in Argo?".

## Alternatives rejected

- **Argo CD.** Best-in-class fan-out and a UI that is genuinely an adoption tool.
  Rejected because the UI is also a ticket funnel ("can you click sync"), and
  because the engine was not the differentiator — the onboarding contract is.
- **CI pushes manifests** (`kubectl apply` from a pipeline). Requires cluster
  credentials in CI, destroys `git log` as audit, and rollback stops being a commit.

## Consequences

- The ADR must state the org cost plainly and what would happen if the org
  standardises on Argo CD: because the output is plain YAML + Kustomize, swapping
  to an `ApplicationSet` is a day's work. That reversibility is why this decision
  is safe.
- If two teams ask for a UI, reconsider — that is a signal, not noise.

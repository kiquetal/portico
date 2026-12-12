---
title: "A local Istio ambient cluster in four commands"
date: 2026-12-12
tags: [istio, ambient, kubernetes, gateway-api, cloudflare]
---

# A local Istio ambient cluster in four commands

This post builds a single-node cluster with Istio ambient mode, puts one service
in the mesh, and exposes it through a Cloudflare Tunnel. It stops before the
routing configuration, which is the exercise in the next post.

Versions used: minikube (docker driver), Kubernetes 1.34, Istio 1.30.3,
Gateway API v1.4.0, cloudflared 2026.12.0. Everything is pinned in
`scripts/cluster-up.sh` and can be overridden with environment variables.

## What ambient changes

Sidecar mode injects an Envoy container into every pod. Ambient mode removes
that container. A per-node agent, **ztunnel**, handles mTLS and L4 policy for
every pod on the node, and an optional per-namespace **waypoint** proxy handles
L7 only where you ask for it. A namespace joins the mesh with one label:

```yaml
metadata:
  labels:
    istio.io/dataplane-mode: ambient
```

No restart is needed and the pods keep a single container.

## Prerequisites

`minikube`, `kubectl`, `helm`, Docker, and about 4 GB of free RAM. A
Cloudflare account with a domain is needed only for the tunnel step.

## 1. Create the cluster and install Istio

```bash
git clone <this repo> && cd lab/ambient-upstream
scripts/cluster-up.sh
```

The script does four things in order:

1. `minikube start -p ambient-lab` with 2 CPUs and 4 GB.
2. Installs the Gateway API CRDs. Kubernetes does not ship them and Istio does
   not install them for you. Without them a `Gateway` object is rejected.
3. Installs four Helm charts in this order: `base` (CRDs), `istiod` with
   `profile=ambient`, `cni`, then `ztunnel`. The order matters because `cni`
   and `ztunnel` expect the control plane to exist.
4. Prints the `istio-system` pods.

Expected result: `istiod`, `istio-cni-node` and `ztunnel` all `Running`.

```bash
kubectl -n istio-system get pods
```

## 2. Deploy a workload in the mesh

```bash
kubectl apply -k base
```

This creates two namespaces. `ambient-lab` carries the ambient label and runs
`hello`. `lab-ingress` has no label, and later holds the Gateway and
cloudflared. Keeping the ingress out of the ambient namespace keeps the
"edge" and the "mesh" visibly separate.

## 3. Prove it is in the mesh

Check that the pod has a single container:

```bash
kubectl -n ambient-lab get pod -l app.kubernetes.io/name=hello \
  -o jsonpath='{.items[0].spec.containers[*].name}'
# app
```

Then ask ztunnel what it knows. Use an `istioctl` that matches the mesh
version; an old binary will not understand ambient output:

```bash
istioctl ztunnel-config workloads | grep hello
# ambient-lab  hello-...  10.244.0.x  minikube  None  HBONE
```

`HBONE` in the last column means traffic to this pod is wrapped in mTLS by
ztunnel. This is the evidence that the namespace label worked.

## 4. Prepare the tunnel

Create a tunnel in the Cloudflare Zero Trust dashboard and copy its token.
Put it in a Secret by hand, so it never reaches git:

```bash
kubectl -n lab-ingress create secret generic cloudflared-token \
  --from-literal=token='<TOKEN>'
kubectl apply -k tunnel
```

Add a public hostname in the dashboard that points to
`http://lab-istio.lab-ingress.svc.cluster.local:80`. The tunnel connects out
from the cluster, so nothing needs a public IP and `minikube tunnel` is not
required.

The tunnel will show HEALTHY, but requests return a Cloudflare 502. The
Service `lab-istio` does not exist yet. Istio creates it when it sees a
`Gateway` named `lab`, and writing that Gateway is exercise 1.

## Where this stands

The cluster, the mesh, the workload and the tunnel are running. Missing:
the `Gateway`, the `HTTPRoute`s, and the `ServiceEntry` and `DestinationRule`
that send `/api` to an external HTTPS upstream. The next post covers those.

## Cleanup

```bash
scripts/cluster-down.sh
```

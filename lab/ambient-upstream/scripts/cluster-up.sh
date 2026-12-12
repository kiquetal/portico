#!/usr/bin/env bash
# Create the cluster and install Istio ambient. Idempotent: safe to re-run.
set -euo pipefail

PROFILE="${PROFILE:-ambient-lab}"
ISTIO_VERSION="${ISTIO_VERSION:-1.30.3}"
GATEWAY_API_VERSION="${GATEWAY_API_VERSION:-v1.4.0}"
MEMORY="${MEMORY:-4g}"
CPUS="${CPUS:-2}"

minikube start -p "$PROFILE" --driver=docker --memory="$MEMORY" --cpus="$CPUS"
kubectl config use-context "$PROFILE"

# Gateway API CRDs are not bundled with Kubernetes or with Istio.
kubectl apply -f "https://github.com/kubernetes-sigs/gateway-api/releases/download/${GATEWAY_API_VERSION}/standard-install.yaml"

# Charts come from the OCI registry. The classic Helm repo
# (istio-release.storage.googleapis.com/charts) returned 403 on 2026-12-12.
CHARTS="oci://gcr.io/istio-release/charts"

# Order matters: base (CRDs) -> istiod -> cni -> ztunnel.
helm upgrade --install istio-base "$CHARTS/base"    -n istio-system --create-namespace --version "$ISTIO_VERSION" --wait
helm upgrade --install istiod     "$CHARTS/istiod"  -n istio-system --version "$ISTIO_VERSION" --set profile=ambient --wait
helm upgrade --install istio-cni  "$CHARTS/cni"     -n istio-system --version "$ISTIO_VERSION" --set profile=ambient --wait
helm upgrade --install ztunnel    "$CHARTS/ztunnel" -n istio-system --version "$ISTIO_VERSION" --wait

kubectl -n istio-system get pods

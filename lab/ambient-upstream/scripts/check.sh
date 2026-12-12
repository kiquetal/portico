#!/usr/bin/env bash
# Acceptance checks. Use the tunnel:   URL=https://lab.example.com scripts/check.sh
# or, with no URL, a temporary port-forward to the Gateway Service.
set -uo pipefail

PF_PID=""
if [ -z "${URL:-}" ]; then
  kubectl -n lab-ingress port-forward svc/lab-istio 8080:80 >/dev/null 2>&1 &
  PF_PID=$!
  trap '[ -n "$PF_PID" ] && kill "$PF_PID"' EXIT
  URL="http://127.0.0.1:8080"
  sleep 2
fi

fail=0
check() { # name, command that must succeed
  if eval "$2" >/dev/null 2>&1; then echo "PASS $1"; else echo "FAIL $1"; fail=1; fi
}

check "/  -> hello" \
  "curl -fsS '$URL/' | grep -q 'hello from ambient-lab'"

check "/api/get -> httpbin (prefix stripped, Host rewritten)" \
  "curl -fsS '$URL/api/get' | grep -q '\"Host\": \"httpbin.org\"' && curl -fsS '$URL/api/get' | grep -q '\"url\": \"http[s]*://httpbin.org/get\"'"

check "no sidecar on hello" \
  "[ \"\$(kubectl -n ambient-lab get pod -l app.kubernetes.io/name=hello -o jsonpath='{.items[0].spec.containers[*].name}')\" = app ]"

exit $fail

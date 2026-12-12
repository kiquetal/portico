# ambient-upstream lab

Istio **ambient** with a Gateway API ingress, one in-mesh service, and one path
(`/api`) that leaves the mesh for an external upstream. The scaffold gives you a
working cluster and workload. You write the traffic config.

```
Internet -> Cloudflare -> cloudflared --> Gateway "lab" (lab-ingress)
                                            |  /      -> hello      (ambient-lab, HBONE/mTLS)
                                            |  /api/* -> ServiceEntry httpbin.org
                                            |            DestinationRule: TLS origination
                                            v
                                         https://httpbin.org
```

## Layout

| path | owner |
| --- | --- |
| `scripts/cluster-up.sh` | provided: minikube + Gateway API CRDs + Istio ambient |
| `base/` | provided: namespaces, `hello` |
| `tunnel/` | provided: `cloudflared` |
| `exercises/` | **yours**: five files, each a spec in comments |
| `scripts/check.sh` | acceptance tests |
| `progress.md` | tick boxes, log surprises |
| `blog/` | post on building the cluster |

## Run it

```bash
scripts/cluster-up.sh
kubectl apply -k base
# tunnel: see tunnel/README.md
```

Then work through `exercises/01..05` in order. Apply each file with
`kubectl apply -f`, run `scripts/check.sh`, tick `progress.md`, commit.

Solutions are on branch `solution` (untested against a live cluster when written;
if one disagrees with the docs, the docs win and that is worth a line in progress.md).

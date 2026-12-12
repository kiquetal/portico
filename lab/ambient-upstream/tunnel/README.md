# tunnel/

1. Zero Trust dashboard > Networks > Tunnels > Create a tunnel > Cloudflared.
   Copy the token (the long string after `--token`).
2. Create the Secret (not in git):

   ```bash
   kubectl apply -f ../base/namespaces.yaml
   kubectl -n lab-ingress create secret generic cloudflared-token \
     --from-literal=token='<TOKEN>'
   ```
3. Add a public hostname, e.g. `lab.<your-domain>`, service type `HTTP`,
   URL `lab-istio.lab-ingress.svc.cluster.local:80`.
4. `kubectl apply -k .` and wait for the tunnel to show HEALTHY.

Until exercise 1 is done the hostname returns Cloudflare error 502. That is
expected: the Service it points at does not exist yet.

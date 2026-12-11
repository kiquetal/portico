# Authentication — login for humans, tokens for machines

This document exists because "we need a login" and "we need `ext_authz`" are
routinely confused. They are different questions, answered by different
components, and in v1 they do not touch.

## The three questions

| question | answered by | mechanism | in v1? |
| --- | --- | --- | --- |
| **Is this a logged-in human?** (authn) | `oauth2-proxy` | reverse proxy, session cookie | **yes — this is the login** |
| **Is this token valid, and for this API?** (authn/claims) | Gateway | `RequestAuthentication` + `AuthorizationPolicy` | yes, for machine callers |
| **May they touch this object?** (authz) | `nomos` | `ext_authz` (`extensionProvider`) | optional |

**Login is row 1. `ext_authz` is row 3.** They are unrelated in v1, and the plan
treats Nomos as a deletable week-5 block.

## Why `ext_authz` cannot implement a login

An `ext_authz` check answers exactly one question per request: **allow or deny**.
It has no session, cannot `Set-Cookie`, and cannot send the browser to Keycloak
and wait for a callback.

Interactive OIDC is a redirect dance **plus** a cookie:

```
302 → Keycloak → login → 302 /oauth2/callback?code=… → server-side token exchange → Set-Cookie
```

That requires something that *terminates the browser's request*. `ext_authz` is a
side-decision made while someone else already owns the request. It can never be
the thing the browser talks to.

Even in pattern A2 the redirect does not come from `ext_authz`: the authenticator
returns `401`, and the **fronting proxy** maps `401 → /oauth2/sign_in`. In nginx
that is `error_page`; in Istio it needs an `EnvoyFilter` or route trickery. That
friction is exactly why v1 uses A1.

## Pattern A1 — reverse proxy per service (v1)

```
client → Gateway (HTTPRoute, host k8s-ambient.kiquetal.dev)
             └─ /* → svc/oauth2-proxy:4180 → upstream http://app.apps.svc:8080
```

The proxy owns the session. `/oauth2/*` is answered by the proxy itself and must
never be behind auth.

```yaml
args:
- --provider=oidc
- --oidc-issuer-url=https://keycloak/realms/platform
- --email-domain=*
- --upstream=http://app.apps.svc.cluster.local:8080/
- --redirect-url=https://k8s-ambient.kiquetal.dev/oauth2/callback
- --reverse-proxy=true          # behind the Gateway / Cloudflare
- --cookie-secure=true
- --cookie-expire=1h
- --cookie-name=_portico_app
- --set-xauthrequest=true       # X-Auth-Request-User / -Email / -Groups
- --pass-access-token=true      # so headers vs JWT can be compared
```

What the service sees, and the one rule that follows: identity arrives as headers
(or a bearer token). The service **reads** identity, it does not verify the world.
Header trust is only safe while the app is unreachable except through the proxy —
that is a `NetworkPolicy`, not a hope.

Placement: a **sibling Deployment in the same namespace**. The app's own
`Deployment` never changes. A sidecar (same pod, `--upstream=http://127.0.0.1:8080`)
gives the strongest isolation but couples lifecycle and scaling, and under ambient
shares one SPIFFE identity with the app.

## Pattern A2 — one authenticator for many services (later)

```yaml
args: [- --upstream=static://202, ...]   # never proxies a byte; 202 = allowed
```

The Gateway consults it via `extensionProvider` and copies `X-Auth-Request-*` on
allow. One Deployment protects N services.

**Precondition, non-negotiable:** the backend must be unreachable except through
the Gateway, or the headers are forgeable. That is why it is not v1 — it moves the
trust boundary into a `NetworkPolicy` we would rather earn first.

When to switch: past ~5 services, because 30 proxies is 30 cookie secrets to rotate
and 30 chances to drift. Until then A1 is honest, debuggable, and teaches the
failure modes.

## The eight things worth learning (the actual transferable knowledge)

| # | what | symptom when you get it wrong |
| --- | --- | --- |
| 1 | exact `redirect_uri` match | `Invalid parameter: redirect_uri` |
| 2 | `--cookie-secure` + HTTPS | login "succeeds", cookie never set |
| 3 | `/oauth2/*` exempt from auth | infinite redirect loop |
| 4 | 302 for browsers, **401 for APIs** | `curl` gets an HTML login page |
| 5 | `--reverse-proxy=true` + explicit `--redirect-url` | redirects to `http://`, silent loop |
| 6 | header trust vs signed JWT | anything in the mesh can forge identity |
| 7 | RP-initiated logout (`end_session_endpoint`) | "logout" leaves the Keycloak SSO session alive |
| 8 | cookie size (4 KB) vs large `groups` claims | login never persists, no error |

## Which proxy, when

| option | wins when |
| --- | --- |
| `oauth2-proxy` | you want a proxy hop, any OIDC IdP, no vendor |
| Cloudflare Access | edge already in front, zero pods, small user count |
| Envoy `oauth2` filter (Istio) | auth inside the Gateway, no extra Deployment |
| Pomerium / Authelia | identity-aware proxy with richer policy, self-hosted |
| Traefik `ForwardAuth` / nginx `auth_request` | that ingress is already there |
| APISIX / Kong / KrakenD plugins | an API gateway is already the front door |

## What this document does not cover

- **Authorization.** Per-route group rules, object ownership, BOLA. That is Nomos,
  and `oauth2-proxy --allowed-group` is per proxy, not per route — it cannot gate
  `/admin` inside a service.
- **Service-to-service.** East-west traffic does not pass the Gateway and is not
  authenticated by any of the above. It relies on mTLS identity plus
  `AuthorizationPolicy`, and saying otherwise would be a lie.

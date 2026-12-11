# Metrics — the four numbers

A platform without numbers is a hobby. These are the only four that matter, and
each one has a defined way of being measured, because "it felt faster" is not
evidence.

| # | number | target | how it is measured |
| --- | --- | --- | --- |
| 1 | **Onboarding lead time** | < 60 min | PR opened → first `200` through the Gateway, timestamped from GitHub + access log |
| 2 | **Unauthorized requests blocked** | > 0, and 0 false negatives | Nomos decision log; one captured 403 with the request that caused it |
| 3 | **Tickets opened for onboarding** | 0 | ticket system query over the period |
| 4 | **Time to rollback** | < 2 min | decision timestamp → traffic back on the previous version |

## 1. Onboarding lead time

Record the **before** number first, for the pilot team, before Portico exists:
how long did the last similar service take, and who was involved? Without that
baseline the "after" number proves nothing.

Then, per onboarding, two timestamps: PR `created_at`, and the first successful
request in the Gateway access log for that host. Do not measure "time to merge" —
merging is not onboarding.

## 2. Blocked unauthorized requests

One is enough to prove enforcement, but it must be **specific**: the request, the
policy that denied it, the identity that made it, the log line. Store it in the
repo. A screenshot of a 403 is not evidence; the decision record is.

Also record the false-negative test: a request that *should* have been blocked and
was, on a path you were not thinking about.

## 3. Tickets

Query the ticket system for the period and count. Zero is the number that makes
the "no tickets" claim true; three is a finding worth fixing, not a rounding error.

## 4. Time to rollback

Rehearse it, don't estimate it. `git revert`, watch Flux reconcile, confirm traffic
moved. Write down the minutes. If it takes 20, say 20 — a slow rollback that is
documented is a maturity signal; a fast one that is imagined is a liability.

## Deliberately not measured

- **Requests per second, latency of the mesh.** Interesting, not the point. If it
  ever matters, `istioctl` and one `curl` timing will do.
- **Uptime of the demo cluster.** It is a lab.
- **Number of components.** Nobody is impressed by a longer `kubectl get pods`.

## What a reviewer actually reads

Not the numbers in isolation, but the sentence that joins them:

> "A team that used to spend three days and four tickets gets their service into
> the mesh in forty minutes by opening a PR; when it breaks, `git revert` puts it
> back in ninety seconds, and the policy that blocked the cross-tenant read is in
> the repo with its log line."

Every one of those clauses must be true and checkable before it is written.

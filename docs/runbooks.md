# Runbooks

Every alert includes a `runbook_url` that links to a section on this page.
Each section answers three questions: **what it means**, **how to check it**, and **how to fix it**.

## AppHighErrorRate
**What it means:** more than 5% of requests (1% in prod) have returned 5xx errors for 5 minutes.

**How to check it:**
1. Grafana → *Sample App - Service Overview*. Find which `path` is failing.
2. In the logs panel at the bottom of the dashboard, set `level = ERROR`. Or use Explore → Loki:
   `{namespace="sample-app", app="sample-app"} | json | level="ERROR"`
3. `kubectl -n sample-app get pods` and `kubectl -n sample-app describe pod <pod>`
4. Check whether a deploy just went out: `helm history sample-app -n sample-app`

**How to fix it:**
- If a bad release caused it: `helm rollback sample-app <previous-revision> -n sample-app`
- If a dependency is failing (for example the database): `/readyz` will show `database: false`. Check RDS events and the security groups.

## AppHighLatencyP95
**What it means:** p95 latency has been above the threshold for 10 minutes.

**How to check it:** Look at the CPU panel. If pods are near their CPU requests, confirm that the HPA is scaling: `kubectl -n sample-app get hpa`. Also check RDS Performance Insights for slow queries.

**How to fix it:** Raise `autoscaling.maxReplicas` or the resource requests. If the HPA is at its maximum and nodes are full, raise the node group's `max_size`.

## AppNoTraffic
**What it means:** Prometheus cannot scrape any of the app's pods.

**How to check it:** `kubectl -n sample-app get pods,endpoints`. Then check that the ServiceMonitor exists and that the NetworkPolicy allows traffic from the `monitoring` namespace.

**How to fix it:** If the pods are crashlooping, read `kubectl logs --previous`. If the image cannot be pulled, check ECR and the node IAM role.

## AppReplicasBelowDesired
**What it means:** fewer pods are available than desired, for 10 minutes.

**How to check it:** `kubectl -n sample-app get events --sort-by=.lastTimestamp`. Look for scheduling failures (`Insufficient cpu`), probe failures, or image pull errors.

## ContainerOOMKilled
**What it means:** a container ran past its memory limit and was killed.

**How to fix it:** Compare the memory panel with the limit. Raise `resources.limits.memory`, or look for a memory leak (memory that grows after every deploy).

## NodeHighCPU
**What it means:** a node has been above 85% CPU for 15 minutes.

**How to fix it:** Check which pods are using the most CPU: `kubectl top pods -A --sort-by=cpu`. Scale the node group, or fix the workload that is using too much.

## LokiIngestionErrors
**What it means:** Loki is rejecting incoming logs, so some logs may be missing.

**How to check it:** `kubectl -n monitoring logs -l app.kubernetes.io/component=write`. Look for S3 permission errors (Pod Identity association) or rate-limit errors (`ingestion_rate_mb`).

---

## Standard operations

| Task | Command / process |
|------|-------------------|
| Roll back the app | `helm rollback sample-app <rev> -n sample-app`, or revert the commit and let CD redeploy |
| Roll back infrastructure | Revert the PR. The plan shows the change and apply runs through the approval gate |
| Scale manually (emergency) | `kubectl -n sample-app patch hpa sample-app -p '{"spec":{"minReplicas":10}}'` |
| Rotate the DB password | Automatic: RDS rotates it and ESO picks it up within `refreshInterval` (1h). To force a refresh: `kubectl annotate externalsecret sample-app-db force-sync=$(date +%s) -n sample-app --overwrite` |
| Upgrade EKS | Bump `kubernetes_version` in tfvars, then PR → plan → apply dev → test → prod. Managed node groups roll their nodes automatically |
| Restore the DB | Point-in-time restore from automated backups (7 days in dev, 14 in prod) into a new instance, then switch `database.host` |

# DevOps Assessment: Production-Ready Platform on AWS

[![CI](https://github.com/shubhamkri/devops-assessment/actions/workflows/ci.yml/badge.svg)](https://github.com/shubhamkri/devops-assessment/actions/workflows/ci.yml)
[![Terraform](https://github.com/shubhamkri/devops-assessment/actions/workflows/terraform.yml/badge.svg)](https://github.com/shubhamkri/devops-assessment/actions/workflows/terraform.yml)

This repository contains a containerised Python service and everything needed to run it in production on AWS:

- the infrastructure, written as code with Terraform
- Kubernetes packaging (Helm chart)
- a CI/CD pipeline that signs every image and promotes it through approval gates
- metrics, alerting and centralised logging
- documentation of the security controls

| Requirement | Where |
|---|---|
| Terraform for production AWS infrastructure | [`terraform/`](terraform/) |
| Containerised sample app | [`app/`](app/), [`app/Dockerfile`](app/Dockerfile) |
| Kubernetes manifests / Helm chart | [`helm/sample-app/`](helm/sample-app/), [`platform/`](platform/) |
| CI/CD (GitHub Actions) | [`.github/workflows/`](.github/workflows/) |
| Monitoring & alerting (Prometheus + Grafana) | [`monitoring/`](monitoring/), chart [`prometheusrule.yaml`](helm/sample-app/templates/prometheusrule.yaml) |
| Centralised logging (Loki + Grafana Alloy) | [`monitoring/loki.values.yaml`](monitoring/loki.values.yaml), [`monitoring/alloy.values.yaml`](monitoring/alloy.values.yaml) |
| Security (IAM, secrets, repo controls) | [Security](#5-security) · [`SECURITY.md`](SECURITY.md) · [`scripts/configure-repo.sh`](scripts/configure-repo.sh) |
| Architecture diagram | [`docs/architecture.md`](docs/architecture.md), [`docs/images/`](docs/images/) |

---

## 1. Architecture

![AWS architecture](docs/images/aws-architecture.png)

**Request path:** User → **AWS WAF** → **ALB** (TLS 1.3, public subnets) → **EKS pods** (private subnets) → **RDS PostgreSQL** (isolated database subnets).

Platform services that run inside the cluster:

| Component | Purpose |
|---|---|
| AWS Load Balancer Controller | Creates the ALB from the Ingress |
| External Secrets Operator | Syncs secrets from AWS Secrets Manager |
| kube-prometheus-stack | Prometheus, Alertmanager, Grafana |
| Loki on S3, with Grafana Alloy | Centralised logs |

More diagrams (CI/CD flow, IAM model, observability flow) and the reasoning behind each choice are in **[docs/architecture.md](docs/architecture.md)**.

### Key design decisions

| Decision | Alternatives considered | Why |
|---|---|---|
| **EKS** for compute | ECS Fargate | Portable Kubernetes skills, Helm, and the Prometheus Operator ecosystem. The assessment also asks for K8s manifests. |
| **One Terraform root stack, per-env `tfvars` + backend** | A copy-pasted directory per env | DRY: dev and prod cannot drift in structure, only in size. |
| Official `terraform-aws-modules` wrapped in thin local modules | Writing VPC/EKS from scratch | Battle-tested and widely reviewed. The wrappers enforce our defaults (private nodes, KMS, IMDSv2, logging). |
| **EKS Pod Identity** | IRSA | Simpler trust policies and no per-cluster OIDC provider. AWS now recommends it. |
| **GitHub OIDC** to AWS | Access keys in GitHub secrets | No long-lived credentials exist to leak. |
| **Loki** on S3 | ELK / OpenSearch | Much cheaper and has no cluster to operate. Logs and metrics share one Grafana UI. |
| **Alloy** as the log agent | Promtail | Promtail is deprecated and Alloy replaces it. |
| **Build once, promote by digest** | A rebuild per environment | The bytes tested in dev are exactly the bytes that run in prod. |

## 2. Repository layout

```
.
├── app/                         FastAPI service, tests, multi-stage Dockerfile
├── terraform/
│   ├── bootstrap/               once per account: state bucket, ECR, GitHub OIDC + CI roles
│   ├── modules/                 vpc · eks · rds · ecr · observability · github-oidc
│   ├── stacks/platform/         root module for one environment (composes the modules)
│   └── environments/{dev,prod}/ backend.hcl + terraform.tfvars (only these differ)
├── helm/sample-app/             app chart (+ values-local/dev/prod)
├── platform/                    namespaces (PSA), CI RBAC, ClusterSecretStore, controller values, pinned chart versions
├── monitoring/                  kube-prometheus-stack, Loki, Alloy values, alerts, Grafana dashboard
├── .github/workflows/           ci.yml · terraform.yml · cd.yml · deploy.yml (reusable)
├── scripts/                     local-up (kind), install-platform (EKS), configure-repo (GitHub controls)
└── docs/                        architecture, runbooks, diagrams
```

## 3. The application

[`app/src/app/main.py`](app/src/app/main.py) is a small FastAPI service built to be operated, not just run:

| Endpoint | Purpose |
|---|---|
| `GET /healthz` | Liveness: the process is up |
| `GET /readyz` | Readiness: dependencies are reachable (DB TCP check). Returns 503 when not ready, so the ALB and K8s stop routing to the pod |
| `GET /api/v1/info` | Version, environment and pod hostname (used by the CD smoke test) |
| `GET /metrics` | Prometheus RED metrics: `http_requests_total`, `http_request_duration_seconds`, in-flight requests |

- It writes **structured JSON logs to stdout** (12-factor), so Loki can filter by field (`| json | level="ERROR"`).
- Metrics are labelled by **route template**, not raw path, which keeps cardinality bounded.
- It runs **one process per container**. Scaling happens through pods (HPA), and metrics stay consistent without a multiprocess registry.

**Dockerfile highlights:**
- multi-stage build
- `python:3.12-slim` with OS patches applied
- pip and setuptools removed from the runtime image
- fixed non-root UID 10001
- `HEALTHCHECK` and OCI labels

The result passes Trivy with 0 HIGH/CRITICAL findings.

## 4. Deployment flow

### 4.1 One-time setup (per AWS account)

```bash
# 1. Bootstrap: state bucket, KMS, ECR, GitHub OIDC provider and CI roles (local state, run by an admin)
cd terraform/bootstrap
cp terraform.tfvars.example terraform.tfvars      # set github_org
terraform init && terraform apply
```
Then put the outputs into the repository:

| Where | What to set |
|---|---|
| `terraform/environments/*/backend.hcl` | `bucket` = `state_bucket` output |
| Repo **variables** | `AWS_REGION`, `AWS_TERRAFORM_PLAN_ROLE_ARN`, `AWS_TERRAFORM_APPLY_ROLE_ARN`, `AWS_ECR_PUSH_ROLE_ARN` |
| **Environment** variables (`dev`, `prod`) | `AWS_DEPLOY_ROLE_ARN`, `EKS_CLUSTER_NAME`, `APP_HOST`, and `RUNNER_LABEL` (prod, self-hosted runner) |

Until these variables exist, the AWS-dependent jobs (CD build/deploy, Terraform plan/apply) are **skipped** rather than failed, so the cloud-free checks (lint, tests, scans, `terraform validate`, Checkov) still gate every PR.

Then run `scripts/configure-repo.sh <owner>/<repo>` to apply branch protection, environments and security features.

No AWS keys are stored in GitHub. Everything above is a role ARN or a name.

### 4.2 Infrastructure changes (GitOps-style via PR)

```
PR touching terraform/ ──► fmt · validate · tflint · checkov ──► plan dev + plan prod (read-only role) ──► plan posted as PR comment
merge to main          ──► apply dev  (GitHub Environment "dev")
                       ──► apply prod (GitHub Environment "prod": required reviewer approval)
```
Manual equivalent: `make tf-plan ENV=dev && make tf-apply ENV=dev`.

After the first apply of an environment, a platform admin installs the cluster add-ons with `make platform ENV=dev` ([`scripts/install-platform.sh`](scripts/install-platform.sh)). This installs:
- AWS Load Balancer Controller and External Secrets Operator
- kube-prometheus-stack, Loki (S3) and Alloy
- dashboards and alerts

Chart versions are pinned in [`platform/versions.env`](platform/versions.env).

### 4.3 Application delivery

| Workflow | Trigger | What it does |
|---|---|---|
| [`ci.yml`](.github/workflows/ci.yml) | every PR / main | ruff, pytest (coverage ≥ 80%), image build and **Trivy** (fails on fixable HIGH/CRITICAL), `helm lint --strict`, **kubeconform** with CRD schemas, **gitleaks**. Uses no cloud credentials, so it is safe for forks. |
| [`cd.yml`](.github/workflows/cd.yml) | merge to main | Build → push to ECR (immutable tag = git SHA, **SBOM + SLSA provenance**) → Trivy on the pushed digest → **cosign keyless signing** → deploy dev → *manual approval* → deploy prod |
| [`deploy.yml`](.github/workflows/deploy.yml) | called by CD | **Verifies the cosign signature**, then runs `helm upgrade --rollback-on-failure --wait`, then `helm test`, then a smoke test through the ALB that checks the new version is live |

**Safe rollouts:**
- `maxUnavailable: 0` keeps full capacity during a rollout.
- Startup, readiness and liveness probes gate traffic to each pod.
- A `preStop` sleep lets the ALB deregister the pod before it stops.
- A PDB protects against node drains.
- If pods never become ready, Helm **rolls back automatically**.

## 5. Security

### IAM design (least privilege, no static credentials)

| Identity | Can do | Trusted for |
|---|---|---|
| `terraform-plan` | ReadOnlyAccess + state bucket | Any branch / PR of this repo |
| `terraform-apply` | Infrastructure changes | Only GitHub Environments `dev`/`prod` (main branch, prod needs approval) |
| `ecr-push` | Push to **this project's** ECR repos | Only `main` and `v*` tags |
| `<env>-github-deploy` | `eks:DescribeCluster`, ECR read; in-cluster **namespace-scoped Role** only | Only GitHub Environment `<env>` |
| Pod Identity roles | LB controller → ELB; ESO → **only this env's secrets**; Loki → **only its bucket**; EBS CSI → volumes | One namespace/service account each |
| EKS admins | `AmazonEKSClusterAdminPolicy` via Access Entry | Platform SSO role (prod) |

### Secrets management
- **Nothing secret is stored in Git, Helm values, Terraform state or CI variables.**
- The RDS master password is **generated and rotated by RDS** in Secrets Manager (`manage_master_user_password`).
- External Secrets Operator syncs it into a Kubernetes Secret. Kubernetes Secrets are **envelope-encrypted with a KMS CMK** in etcd.
- The Alertmanager/Grafana credentials secret is created *empty* by Terraform. Its value is set out-of-band.
- Alloy **masks** `password=`/`token=`-style values before logs leave the node.

### Network and runtime
- Nodes and pods have no public IPs. The database subnets have no internet route at all. The RDS security group only accepts traffic from the EKS node SG.
- WAF in front of the ALB: AWS managed rule groups, IP reputation list, per-IP rate limit, and request logging with auth headers redacted.
- TLS everywhere: ALB with a TLS 1.3 policy, `rds.force_ssl=1`, and S3 bucket policies that deny non-TLS requests.
- Pods follow Pod Security `restricted`:
  - non-root user, read-only root filesystem
  - all Linux capabilities dropped
  - `seccomp: RuntimeDefault`
  - no service account token mounted
- Each app has a **default-deny NetworkPolicy**, enforced by VPC CNI network policy support.
- Nodes require **IMDSv2 with hop limit 1**, so pods cannot read the node's IAM credentials. EBS volumes are encrypted and SSM is used instead of SSH.
- Encryption at rest with KMS CMKs (with rotation) for RDS, S3 (state and Loki), Secrets Manager, ECR, EKS secrets and WAF logs.

### Supply chain and repository controls
- Every third-party GitHub Action is **pinned to a commit SHA**. Dependabot covers pip, Docker, Actions and Terraform.
- `permissions:` are least-privilege per job, and the default `GITHUB_TOKEN` is read-only.
- Images use immutable ECR tags and scan on push. They are signed with cosign, and **the signature is verified before every deploy**.
- `main` is protected by a ruleset ([`scripts/configure-repo.sh`](scripts/configure-repo.sh)):
  - PRs with CODEOWNERS review, approval of the last push, and resolved conversations
  - required status checks
  - signed commits and linear history
  - no force-push or deletion
- Secret scanning with push protection, gitleaks in CI, and a pre-commit config ([`.pre-commit-config.yaml`](.pre-commit-config.yaml)).
- IaC scanning: **Checkov passes with 0 failures**. The 7 skips are justified line by line in [`.checkov.yaml`](.checkov.yaml) and inline comments. **tflint** is clean.

## 6. Monitoring and alerting strategy

**Metrics:** kube-prometheus-stack, using Prometheus HA pairs and Alertmanager.

The **RED** method covers the service (Rate, Errors, Duration, from the app's own metrics). The **USE** method covers infrastructure (node-exporter, kube-state-metrics and cAdvisor, with the chart's default rules).

Alerts are on **symptoms users feel**, not on every cause. Recording rules keep alert evaluation cheap.

| Alert | Condition | Severity |
|---|---|---|
| `AppHighErrorRate` | 5xx ratio > 5% (prod 1%) for 5m | critical |
| `AppHighLatencyP95` | p95 > 500ms (prod 300ms) for 10m | warning |
| `AppNoTraffic` | no healthy scrape target for 5m | critical |
| `AppReplicasBelowDesired` | available < desired for 10m | warning |
| `ContainerOOMKilled`, `NodeHighCPU`, `LokiIngestionErrors` | platform health | warning |
| ~150 default rules | node, kubelet, pods, PVCs, Prometheus itself | mixed |

**Routing:**
- `critical` goes to `#alerts-critical` (or PagerDuty), and `warning` goes to `#alerts-warning`.
- Alerts are grouped by alertname and namespace, and a critical alert inhibits the matching warning.
- `Watchdog` is the dead-man's switch.
- Every alert carries a `runbook_url` that points to **[docs/runbooks.md](docs/runbooks.md)**.

**Dashboard:** *Sample App - Service Overview* ([JSON](monitoring/dashboards/sample-app-overview.json)) shows request rate, error ratio, p50/p95/p99 latency, CPU and memory per pod, restarts, and a **Loki logs panel** with level and text filters. Metrics and logs for an incident are on one screen.

## 7. Centralised logging

```
pod stdout (JSON) → /var/log/pods → Alloy DaemonSet (CRI parse, k8s labels, level label, secret masking)
                 → Loki (SimpleScalable, 3× replication) → S3 (KMS, lifecycle: IA after 30d, delete after 90d)
```

**Labels are kept low-cardinality:** namespace, pod, container, app, node, level and cluster. Everything else stays in the JSON body and is queried with `| json`.

Example queries:
```logql
{namespace="sample-app", app="sample-app"} | json | level="ERROR"
sum by (status) (count_over_time({app="sample-app"} | json | status >= 500 [5m]))
```

AWS-native logs go to **CloudWatch**: EKS control-plane logs (including audit), VPC flow logs, WAF logs and RDS logs.

## 8. Operational approach

| Area | Approach |
|---|---|
| **Availability** | 3 AZs, a NAT per AZ, Multi-AZ RDS, pods spread across zones and nodes, a PDB with `minAvailable: 2` in prod, HPA 3–20 |
| **Scaling** | HPA on CPU and memory with fast scale-up and slow scale-down (5 min stabilisation). Node groups have min/max limits; Karpenter is the next step |
| **Releases** | Every change goes through a PR. Images are promoted dev → prod by digest. Rollback happens automatically on failure, or manually with `helm rollback` / revert |
| **Backups / DR** | RDS automated backups (14 days in prod) with point-in-time restore and a final snapshot on delete. Terraform state is versioned in S3. The infrastructure is fully reproducible from code |
| **Upgrades** | Bump the EKS version in tfvars, then PR → plan → dev → prod. Chart and image versions are pinned and bumped by PR |
| **Incident response** | Alert → runbook → Grafana dashboard (metrics and logs together) → rollback if a release caused it |
| **Cost** | Dev uses spot nodes, a single NAT, a small single-AZ RDS and 14-day log retention. Logs go to S3 rather than Elasticsearch. ECR lifecycle policies are in place |
| **Guard rails** | `allowed_account_ids` stops Terraform from running against the wrong account. `deletion_protection` is on for prod EKS, RDS and the ALB. `prevent_destroy` protects the state bucket |

## 9. Assumptions

- The region is `ap-south-1`. The AWS account ID (`111111111111`), domains (`example.com`) and ACM certificate / WAF / RDS ARNs in the tfvars and Helm values are **placeholders**; replace them with real values (Terraform outputs) before applying.
- The design uses **one AWS account**, with environments isolated by VPC, cluster, KMS key and IAM. In a real organisation, dev and prod would be **separate accounts** under AWS Organizations with SCPs. The code supports this: each account runs its own bootstrap and `allowed_account_ids`.
- An ACM certificate and a DNS record for the app host already exist. ExternalDNS and cert automation are out of scope.
- The **prod** Kubernetes API is IP-restricted, so prod deploys run on a **self-hosted runner inside the VPC** (`RUNNER_LABEL`). Dev uses GitHub-hosted runners against an IAM-authenticated public endpoint.
- The sample app is stateless. RDS is included to demonstrate the secret-management path end to end.
- As the brief allows, the infrastructure was **not applied to a real AWS account**. See [Validation](#11-validation-performed) for what was verified.

## 10. Trade-offs and next steps

- **The Terraform apply role uses AdministratorAccess.** It can only be assumed from approval-gated GitHub Environments on `main`, but its permissions are still broad. In a real organisation it would carry a permissions boundary or a curated policy (`apply_permissions_boundary_arn` / `apply_policy_arns` already exist), and it would run per account.
- **Argo CD (GitOps pull model)** instead of `helm upgrade` from CI. With it, CI would not need cluster credentials, and drift would be reconciled automatically.
- **Karpenter** for faster and cheaper node autoscaling (spot and instance-type flexibility).
- **SLO-based burn-rate alerts** (for example with Sloth or Pyrra) instead of fixed-threshold alerts.
- **Admission policy** (Kyverno) to *enforce* signed images, required labels and resource limits at the cluster level.
- Tracing with OpenTelemetry and Tempo, which would complete metrics, logs and traces in one Grafana.

## 11. Validation performed

| Check | Result |
|---|---|
| `ruff` lint + format, `pytest` (6 tests) | ✅ pass |
| Docker build + container smoke test (non-root UID 10001, healthcheck, JSON logs, `/metrics`) | ✅ pass |
| Trivy image scan (HIGH/CRITICAL, fixable) | ✅ 0 findings |
| `terraform fmt` / `validate` (bootstrap + platform stack) | ✅ 0 errors, 0 warnings |
| `tflint` (recommended + AWS ruleset) | ✅ 0 issues |
| Checkov (own code) | ✅ 248 passed, 0 failed, 7 justified skips |
| `helm lint --strict` for local/dev/prod values | ✅ pass |
| kubeconform (K8s 1.35 + CRD schemas) for dev/prod manifests | ✅ pass (CI) |
| gitleaks over full git history | ✅ no leaks |
| GitHub Actions on `main` | ✅ CI and Terraform static checks green. AWS-dependent jobs skip until AWS is bootstrapped |

## 12. Run it locally

**Prerequisites:** Docker, kind, kubectl and Helm.

```bash
make test          # lint + unit tests
make run           # app on http://localhost:8080
make local-up      # kind cluster with app + Prometheus + Grafana + Alertmanager + Loki + Alloy
make local-down
make help          # all targets
```

After `make local-up`, run these and open the URLs:
```bash
kubectl -n monitoring port-forward svc/kps-grafana 3000:80     # http://localhost:3000  (admin / admin-local)
kubectl -n sample-app port-forward svc/sample-app 8080:80      # http://localhost:8080/api/v1/info
```

> On Linux, kind needs higher inotify limits:
> `sudo sysctl -w fs.inotify.max_user_instances=512 fs.inotify.max_user_watches=524288`

# Architecture

Rendered PNGs are in [`docs/images/`](images/). They are regenerated from the Mermaid sources below with `make diagrams`.

![AWS architecture](images/aws-architecture.png)

## 1. AWS infrastructure (one environment)

```mermaid
flowchart TB
    user([Users]) -->|HTTPS| waf

    subgraph aws["AWS account · ap-south-1"]
        waf["AWS WAF<br/>managed rules + rate limit"] --> alb

        subgraph vpc["VPC 10.x.0.0/16 · 3 AZs"]
            subgraph pub["Public subnets"]
                alb["Application Load Balancer<br/>TLS 1.3 (ACM)"]
                nat["NAT Gateway<br/>(1 per AZ in prod)"]
            end

            subgraph priv["Private subnets"]
                subgraph eks["EKS cluster (managed node groups, IMDSv2)"]
                    subgraph nsapp["ns: sample-app (PSA restricted)"]
                        pods["sample-app pods<br/>HPA 3–20 · PDB · NetworkPolicy"]
                    end
                    subgraph nsmon["ns: monitoring"]
                        prom["Prometheus (HA)"]
                        am["Alertmanager"]
                        graf["Grafana"]
                        loki["Loki"]
                        alloy["Alloy DaemonSet"]
                    end
                    subgraph nsplat["ns: kube-system / external-secrets"]
                        lbc["AWS LB Controller"]
                        eso["External Secrets Operator"]
                    end
                end
            end

            subgraph db["Database subnets (no internet route)"]
                rds[("RDS PostgreSQL<br/>Multi-AZ · KMS · force SSL")]
            end
        end

        sm["Secrets Manager<br/>(RDS-managed rotation)"]
        s3loki[("S3 · Loki chunks")]
        ecr[("ECR · immutable tags<br/>scan on push")]
        kms{{"KMS CMKs"}}
        cw["CloudWatch<br/>EKS control-plane · VPC flow · WAF logs"]
    end

    alb -->|target-type ip| pods
    pods -->|5432 TLS| rds
    eso -->|Pod Identity| sm
    eso -. creates K8s Secret .-> pods
    lbc -. manages .-> alb
    alloy -->|pod logs| loki
    loki -->|Pod Identity| s3loki
    prom -->|scrape /metrics| pods
    prom --> am -->|Slack / PagerDuty| oncall([On-call])
    graf --> prom
    graf --> loki
    eks -->|pull| ecr
    priv --> nat --> internet([Internet])
    kms -.-> rds & s3loki & sm & ecr
```

### Why this layout

| Decision | Reason |
|----------|--------|
| Three subnet tiers | Only the ALB and NAT are public. Nodes have no public IPs, and the database has no route to the internet at all. |
| 3 AZs and a NAT per AZ in prod | An outage in one AZ does not take down the other AZs or their egress. Dev uses 2 AZs and 1 NAT to keep cost down. |
| EKS managed node groups | AWS handles node patching and replacement. Updates roll 33% of nodes at a time, and pods are protected by PDBs. |
| ALB with `target-type: ip` | Traffic goes straight to pod IPs without the NodePort hop. Health checks use `/readyz`. |
| EKS Pod Identity instead of IRSA | Simpler trust setup and no OIDC provider per cluster. Each controller has its own IAM role, scoped to its namespace and service account. |
| EKS Access Entries | Cluster access is managed through the AWS API, so there is no `aws-auth` ConfigMap to drift. CI gets a Kubernetes group, not cluster-admin. |
| RDS-managed master password | The password is never in Terraform state or Git, and RDS rotates it in Secrets Manager. |
| Loki on S3 | Cheap, durable and stateless log storage, compared with running Elasticsearch. |

## 2. CI/CD flow

```mermaid
flowchart LR
    dev([Developer]) -->|PR| pr

    subgraph pr["Pull request (no cloud credentials)"]
        lint["ruff + pytest<br/>coverage ≥ 80%"]
        img["docker build<br/>Trivy scan"]
        helm["helm lint<br/>kubeconform"]
        leaks["gitleaks"]
        tf["terraform fmt/validate<br/>tflint · checkov"]
        plan["terraform plan<br/>(read-only role) → PR comment"]
    end

    pr -->|review by CODEOWNERS<br/>+ required checks| main[(main)]

    main --> build["Build & push to ECR<br/>tag = git SHA<br/>SBOM + provenance"]
    build --> sign["cosign keyless sign"]
    sign --> ddev["Deploy dev<br/>verify signature → helm upgrade<br/>--rollback-on-failure → helm test"]
    ddev --> gate{{"Manual approval<br/>(GitHub Environment: prod)"}}
    gate --> dprod["Deploy prod<br/>same image digest"]

    main --> tfapply["terraform apply dev → prod<br/>(approval-gated apply role)"]
```

## 3. Identity and access model

```mermaid
flowchart LR
    gh["GitHub Actions<br/>OIDC token"] -->|sub = pull_request / any branch| plan["terraform-plan role<br/>ReadOnlyAccess + state"]
    gh -->|sub = environment:dev / prod| apply["terraform-apply role"]
    gh -->|sub = ref:main / tags v*| push["ecr-push role<br/>push to own repos only"]
    gh -->|sub = environment:<env>| deploy["&lt;env&gt;-github-deploy role<br/>eks:DescribeCluster + ECR read"]
    deploy -->|EKS Access Entry| grp["K8s group app-deployers<br/>Role in ns sample-app only"]

    subgraph pods["Workloads (EKS Pod Identity)"]
        lbc["aws-load-balancer-controller → ELB APIs"]
        eso["external-secrets → only this env's secrets"]
        lk["loki → only its S3 bucket"]
        ebs["ebs-csi → EBS volumes"]
    end
```

## 4. Observability data flow

```mermaid
flowchart LR
    app["sample-app<br/>/metrics (RED)<br/>JSON logs → stdout"] -->|scrape 30s| prom[Prometheus]
    ksm["kube-state-metrics<br/>node-exporter<br/>cAdvisor"] --> prom
    app -->|/var/log/pods| alloy[Alloy] -->|push, secrets masked| loki[Loki → S3]
    prom -->|recording + alert rules| am[Alertmanager]
    am -->|critical| crit["#alerts-critical / PagerDuty"]
    am -->|warning| warn["#alerts-warning"]
    prom --> graf[Grafana]
    loki --> graf
```

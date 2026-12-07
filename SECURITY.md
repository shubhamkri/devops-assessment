# Security Policy

## Reporting a vulnerability
Please **do not open a public issue**. Use GitHub's
[private vulnerability reporting](https://github.com/shubhamkri/devops-assessment/security/advisories/new) for this repository.
We acknowledge reports within 2 business days.

## Controls in this repository
| Area | Control |
|------|---------|
| Cloud access from CI | GitHub OIDC → short-lived AWS role sessions; no static keys |
| Least privilege | Separate roles: terraform-plan (read-only), terraform-apply (approved env only), ecr-push (main only), per-env deploy (namespace RBAC only) |
| Secrets | AWS Secrets Manager (RDS-managed rotation) → External Secrets Operator → K8s Secret (KMS envelope-encrypted). Nothing secret in Git, Helm values or CI vars |
| Supply chain | Actions pinned by SHA, Dependabot, Trivy image + gitleaks + Checkov scans, SBOM + provenance, cosign keyless signing verified before deploy, immutable ECR tags |
| Runtime | Non-root, read-only rootfs, dropped capabilities, seccomp, Pod Security `restricted`, default-deny NetworkPolicy, IMDSv2 hop limit 1 |
| Repository | Protected `main`, required reviews from CODEOWNERS, required status checks, signed commits, no force-push (see `scripts/configure-repo.sh`) |

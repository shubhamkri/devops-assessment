#!/usr/bin/env bash
# Apply repository controls with the GitHub CLI (run once by a repo admin).
#   usage: scripts/configure-repo.sh <owner>/<repo>
set -euo pipefail
REPO="${1:?usage: $0 <owner>/<repo>}"

echo "==> Branch ruleset for main"
gh api -X POST "repos/$REPO/rulesets" --input - <<JSON
{
  "name": "protect-main",
  "target": "branch",
  "enforcement": "active",
  "conditions": { "ref_name": { "include": ["refs/heads/main"], "exclude": [] } },
  "rules": [
    { "type": "deletion" },
    { "type": "non_fast_forward" },
    { "type": "required_linear_history" },
    { "type": "required_signatures" },
    { "type": "pull_request", "parameters": {
        "required_approving_review_count": 1,
        "dismiss_stale_reviews_on_push": true,
        "require_code_owner_review": true,
        "require_last_push_approval": true,
        "required_review_thread_resolution": true } },
    { "type": "required_status_checks", "parameters": {
        "strict_required_status_checks_policy": true,
        "required_status_checks": [
          { "context": "App - lint & test" },
          { "context": "Image - build & scan" },
          { "context": "Helm - lint & schema validation" },
          { "context": "Secret scan (gitleaks)" },
          { "context": "fmt / validate / tflint / checkov" } ] } }
  ]
}
JSON

echo "==> Security features"
gh api -X PATCH "repos/$REPO" --input - <<JSON
{ "security_and_analysis": {
    "secret_scanning": { "status": "enabled" },
    "secret_scanning_push_protection": { "status": "enabled" } },
  "delete_branch_on_merge": true,
  "allow_merge_commit": false,
  "allow_squash_merge": true,
  "allow_rebase_merge": false }
JSON
gh api -X PUT "repos/$REPO/vulnerability-alerts"
gh api -X PUT "repos/$REPO/private-vulnerability-reporting"

echo "==> Default GITHUB_TOKEN permissions: read-only"
gh api -X PUT "repos/$REPO/actions/permissions/workflow" \
  -f default_workflow_permissions=read -F can_approve_pull_request_reviews=false

echo "==> Deployment environments"
gh api -X PUT "repos/$REPO/environments/dev" --input - <<JSON
{ "deployment_branch_policy": { "protected_branches": true, "custom_branch_policies": false } }
JSON
ME=$(gh api user -q .id)
gh api -X PUT "repos/$REPO/environments/prod" --input - <<JSON
{ "wait_timer": 0,
  "prevent_self_review": false,
  "reviewers": [ { "type": "User", "id": $ME } ],
  "deployment_branch_policy": { "protected_branches": true, "custom_branch_policies": false } }
JSON
echo "Done. Now set environment variables (AWS_REGION, AWS_DEPLOY_ROLE_ARN, EKS_CLUSTER_NAME, APP_HOST) per environment."

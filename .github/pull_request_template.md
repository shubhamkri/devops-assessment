## What & why
<!-- What does this change and why is it needed? Link the ticket. -->

## Type
- [ ] App code
- [ ] Infrastructure (Terraform)
- [ ] Kubernetes / Helm
- [ ] CI/CD
- [ ] Monitoring / logging

## Checklist
- [ ] Tests added/updated and CI is green
- [ ] `terraform plan` output reviewed (no unexpected destroys)
- [ ] No secrets, credentials or account-specific values committed
- [ ] Alerts/dashboards updated if behaviour changed
- [ ] Rollback plan understood (Helm rollback / revert commit)

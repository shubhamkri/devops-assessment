SHELL := /bin/bash
.DEFAULT_GOAL := help
ENV ?= dev
STACK := terraform/stacks/platform

help: ## Show targets
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN{FS=":.*?## "}{printf "  \033[36m%-18s\033[0m %s\n",$$1,$$2}'

# --- app ----------------------------------------------------------------------
test: ## Lint + unit tests (in a python:3.12 container)
	docker run --rm -v "$$PWD/app":/w -w /w python:3.12-slim sh -c \
	  "pip install -q -r requirements-dev.txt && ruff check . && ruff format --check . && pytest -q -p no:cacheprovider"

build: ## Build the container image
	docker build -t sample-app:local --build-arg APP_VERSION=local app

scan: build ## Trivy scan of the image
	docker run --rm -v /var/run/docker.sock:/var/run/docker.sock aquasec/trivy:latest \
	  image --severity HIGH,CRITICAL --ignore-unfixed sample-app:local

run: build ## Run the app on localhost:8080
	docker run --rm -p 8080:8080 sample-app:local

# --- kubernetes ---------------------------------------------------------------
helm-lint: ## Lint the chart for every environment
	for f in values-local.yaml values-dev.yaml values-prod.yaml; do helm lint helm/sample-app -f helm/sample-app/$$f --strict; done

local-up: ## Full stack on kind (app + Prometheus + Grafana + Loki + Alloy)
	./scripts/local-up.sh

local-down: ## Delete the kind cluster
	./scripts/local-down.sh

# --- terraform ----------------------------------------------------------------
tf-check: ## fmt + validate all stacks
	terraform fmt -check -recursive terraform
	for d in terraform/bootstrap $(STACK); do terraform -chdir=$$d init -backend=false -input=false >/dev/null && terraform -chdir=$$d validate; done

tf-plan: ## terraform plan for ENV=dev|prod
	terraform -chdir=$(STACK) init -reconfigure -backend-config=../../environments/$(ENV)/backend.hcl
	terraform -chdir=$(STACK) plan -var-file=../../environments/$(ENV)/terraform.tfvars -out=tfplan

tf-apply: ## terraform apply the saved plan for ENV
	terraform -chdir=$(STACK) apply tfplan

checkov: ## IaC security scan
	docker run --rm -v "$$PWD":/repo -w /repo bridgecrew/checkov:latest -d terraform --config-file .checkov.yaml --compact

platform: ## Install cluster add-ons on EKS for ENV
	./scripts/install-platform.sh $(ENV)

diagrams: ## Re-render Mermaid diagrams in docs/ to PNG
	./scripts/render-diagrams.sh

.PHONY: help test build scan run helm-lint local-up local-down tf-check tf-plan tf-apply checkov platform diagrams

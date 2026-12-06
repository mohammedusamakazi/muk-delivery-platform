# MUK delivery platform: GitOps, signed releases and self-healing canaries.
# Every target is a thin wrapper around a script in scripts/ or tests/e2e/; CI calls the same targets.

ENV ?= dev
REVISION ?= main

.DEFAULT_GOAL := help
.PHONY: help validate cluster bootstrap wait gate smoke demo-bad demo-good demo-reset e2e argocd-ui diagnose down

help: ## list targets
	@grep -E '^[a-z0-9-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{ printf "  make %-11s %s\n", $$1, $$2 }'

validate: ## render every overlay, check schemas, digests and policy tests (no cluster needed)
	./scripts/validate.sh

cluster: ## create a local kind cluster (plays the dev cluster)
	./scripts/cluster.sh up

bootstrap: ## install Argo CD and hand it the root Application (ENV=dev, REVISION=main)
	./scripts/bootstrap.sh $(ENV) $(REVISION)

wait: ## wait until every Argo CD Application is Synced and Healthy
	./scripts/wait-healthy.sh

gate: ## prove the admission gate: signed+digest+limits admitted, everything else denied
	./tests/e2e/policy-gate.sh

smoke: ## customer checks through the gateway: browse, stock, order, payment
	./tests/e2e/smoke.sh

demo-bad: ## ship a broken catalog canary and watch it roll back on its own
	./tests/e2e/canary.sh bad $(REVISION)

demo-good: ## ship a healthy catalog canary and watch it promote itself to 100%
	./tests/e2e/canary.sh good $(REVISION)

demo-reset: ## point the storefront back at its environment after a demo
	./tests/e2e/canary.sh reset $(REVISION)

e2e: cluster bootstrap wait gate smoke demo-bad demo-good ## everything CI does, in order

argocd-ui: ## open Argo CD on http://localhost:8081 (user admin)
	@echo "password: $$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d)"
	kubectl -n argocd port-forward svc/argocd-server 8081:80

diagnose: ## dump Applications, Rollouts, analysis runs, events and logs
	./scripts/diagnose.sh

down: ## delete the kind cluster
	./scripts/cluster.sh down

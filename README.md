# Retail Store Orchestrator

This repository is the central scheduler and coordinator for the split
retail-store platform.

## Repository responsibilities

- `retail-store-infra`: Terraform infrastructure and ARC lifecycle.
- `retail-store-app`: application test, build, deploy, smoke and undeploy.
- `retail-store-orchestrator`: schedules and waits for both repositories in
  dependency order.

## Create flow

Infrastructure create -> ARC install -> ARC smoke test -> application tests ->
image build/push -> Helm deployment.

## Destroy flow

Application undeploy -> application resource verification -> ARC uninstall ->
Terraform destroy -> AWS cleanup verification.

Scheduled retry opportunities run every five minutes from 08:00 through 08:55
IST for create and 21:00 through 21:55 IST for destroy. After one scheduled
operation succeeds, later opportunities for the same IST day are safe no-ops.

Manual `workflow_dispatch` runs are never deduplicated.

## Required `dev` environment

Secret:

- `GH_APP_PRIVATE_KEY`

Variables:

- `GH_APP_ID`
- `GH_APP_INSTALLATION_ID`
- `INFRA_REPOSITORY`
- `APP_REPOSITORY`
- `INFRA_REF`
- `APP_REF`

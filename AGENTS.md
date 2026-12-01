# helm-charts

## Shared Rod context

Before repository work, read the [shared rules](https://github.com/svetoch-dev/rod-docs/blob/docs/rep-7-context-map/docs/ai/shared-rules.md), [map.md](https://github.com/svetoch-dev/rod-docs/blob/docs/rep-7-context-map/docs/ai/map.md), and [repositories.md](https://github.com/svetoch-dev/rod-docs/blob/docs/rep-7-context-map/docs/ai/repositories.md) on the temporary `rod-docs` branch `docs/rep-7-context-map`. Use a local copy only after verifying the linked ref. Report inaccessible required instructions and pause work that depends on them. Look for applicable shared skills at the same ref.

## Purpose

Argo CD App-of-Apps is the main integration path. It assembles shared charts, product charts, and manifests into Kubernetes environments. Service charts can also be used separately with their values, dependencies, and any required CRDs. Environment configuration stays in the consuming repository.

## Repository map

Start here, then load the affected scope. Read [chart rules](charts/AGENTS.md) before the relevant child guide when changing anything under `charts/`. Resolve chart dependencies and revisions from the caller.

| Path | Inputs | Outputs and consumers | Where to read next |
|---|---|---|---|
| `charts/environments/` | Product `envs.yaml` and tfvars when enabled | Root or per-environment Argo CD Applications. Per-environment Applications select `charts/environment/` and pass environment values. | [Environment selection](charts/environments/AGENTS.md) |
| `charts/environment/` | Environment globals, `env.yaml`, and `envApps` when supplied | Child Applications that select charts, CRDs, or manifests for Argo CD | [Child Applications](charts/environment/AGENTS.md) |
| `charts/` service and infrastructure charts | Chart values and dependencies declared in `Chart.yaml` | Kubernetes manifests when rendered independently or by Argo CD. This includes the controller chart at `charts/argocd/`. | [Chart rules](charts/AGENTS.md), then the affected chart's README, values, and templates |
| `charts/chart_deps/app/` | Workload values and helper arguments | The `common/` chart renders workload resources. The `core/` library supplies helpers to `common/` and other charts. | [Workload and helper context](charts/chart_deps/app/AGENTS.md) |
| `crds/` | Operator sources at pinned upstream versions | Vendored CRD manifests selected by the environment's CRD Application | [CRD sources](crds/AGENTS.md) |

## Local rules

- Record meaningful chart changes in [`CHANGELOG.md`](CHANGELOG.md) and dependency version changes as `<from_version> -> <to_version>`. See [`UPGRADING.md`](UPGRADING.md) for consumer migrations.

## Checks

- Run `pre-commit run --files <changed-files>` after installing the [repository hooks](README.md#prerequisites). The YAML hook excludes Helm YAML templates and vendored CRDs. Check rendered manifests separately.
- For chart changes, run `helm lint <chart> -f <fixture>` and `helm template <release> <chart> -n <namespace> -f <fixture>` with neutral inputs. Add `-f charts/globals.yaml` before the fixture where the chart uses shared globals. Use the checks in the affected module instructions to choose inputs and verify output.

# Upgrade to 12.0.0-alpha

## RabbitMQ operator migration

Keep the release name and destination namespace unchanged. The new operator
chart uses cert-manager for topology validation. Review the rendered diff
before syncing. Cluster-scoped roles, bindings and the validating webhook
now retain the full namespace suffix. Long names previously truncated by
Bitnami can change. Check that the replacement bindings and webhook Service
are ready before retiring obsolete resources. A stale webhook with
`failurePolicy: Fail` can block topology changes.

The topology container is now named `rabbitmq-messaging-topology-operator`.
Update log filters or dashboards that select the previous container name.
The operator chart takes its webhook Service, `certs` and `issuers` settings
under `msgTopologyOperator`. Keep the Service port named `https`.

The cluster chart selects Services in its own namespace by default.
To retain cross-namespace discovery, set `serviceMonitor.namespaceSelector: any`.
If multiple virtual hosts share a policy name, the Kubernetes resource names
gain a virtual host prefix. Review those replacements before syncing.
The policy names inside RabbitMQ stay unchanged.

## RabbitMQ Messaging Topology Operator Secret labels

This release upgrades the Messaging Topology Operator from `1.18.2` to
`1.20.6`. Before syncing the RabbitMQ chart, label existing
operator-generated `<user>-user-credentials` Secrets with
`rabbitmq.com/topology-operator: "true"`. The operator's Secret cache only
includes labeled Secrets. If it misses an existing credentials Secret, it
tries to create it again and the corresponding `User` can report
`Ready=False` with `FailedCreateOrUpdate` and an `already exists` error.

For each affected `User`, run the following against its cluster and namespace.
Replace `example` with the namespace and `app-user` with the `User` name.
The label can also be added after the upgrade. It only changes Secret metadata.

```sh
kubectl -n example label secret app-user-user-credentials rabbitmq.com/topology-operator=true
```

After the upgrade, verify that the operator has reconciled the user:

```sh
kubectl -n example wait --for=condition=Ready users.rabbitmq.com/app-user --timeout=2m
```

The label also applies to user-provided Secrets referenced by topology resources.
See the [RabbitMQ Secret label requirements](https://www.rabbitmq.com/kubernetes/operator/using-topology-operator#secret-label-requirement).

# Upgrade to v11

## Environment values schema

Version 11 replaces the legacy templated environment values with structured Helm
values. Migrate the root `envs.yaml` and every environment `env.yaml` before syncing
the root Argo CD Application.

Do not sync a partially migrated configuration. The new charts no longer read the
legacy top-level `envs`, `repository`, `global.registry`, `global.bucket`,
`global.network`, `global.cloud.type`, or `global.company.teams` values.

### 1. Convert the root `envs.yaml`

Move repository and environment definitions under `global`:

```yaml
global:
  company:
    name: example
    domain: example.com

  ci:
    type: gha

  repo:
    type: github
    provider: github.com
    group: example-org
    name: infrastructure

  envs:
    internal:
      name: internal
      short_name: int
      type: internal
      users: {}
      registry:
        type: gar
        url: "{{ .Values.global.env.cloud.location.region }}-docker.pkg.dev/{{ .Values.global.env.cloud.id }}/containers"
      dns:
        domain: "{{ .Values.global.env.short_name }}.{{ .Values.global.company.domain }}"
        type: gcp
      cloud:
        name: gcp
        id: example-internal
        location:
          region: europe-west2
        network:
          int_nat_gw: 192.0.2.10
      kubernetes:
        server: https://kubernetes.default.svc

    production:
      name: production
      short_name: prd
      type: product
      users: {}
      registry:
        type: gar
        url: "{{ .Values.global.env.cloud.location.region }}-docker.pkg.dev/{{ .Values.global.env.cloud.id }}/containers"
      dns:
        domain: "{{ .Values.global.env.short_name }}.{{ .Values.global.company.domain }}"
        type: gcp
      cloud:
        name: gcp
        id: example-production
        location:
          region: europe-west2
        network:
          int_nat_gw: 192.0.2.10
      kubernetes:
        server: https://example.invalid
```

The key under `global.envs` is the logical environment key. `name` is the logical
environment name. It replaces the old `long_name` value.

Set `global.envs.<key>.enabled: false` for any environment that must not generate
an Argo CD Application.

Keep `cloud.name` and `short_name` unchanged during this migration if existing
`cloud_short_name` values and resource names must remain unchanged. Changing either
value can make Argo CD create new Applications and delete the old ones.

Use this field mapping when converting existing values:

| Legacy value | Version 11 value |
| --- | --- |
| `repository.url` | `global.repo.url`, generated by `environments` from `global.repo.type/provider/group/name`; set it explicitly only when deploying `environment` directly |
| `repository.revision` | `global.repo.revision` |
| `envs` | `global.envs` |
| `global.company.domain.root` | `global.company.domain` |
| `global.company.domain.env` | `global.env.dns.domain` |
| `global.company.teams` | `global.env.users` |
| `global.access.teams` | `global.access.roles` |
| `global.registry.url` or `global.env.registry` | `global.env.registry.url` |
| `global.bucket.type` | `global.env.cloud.buckets.type` (optional override; otherwise derived from `global.env.cloud.name`) |
| `global.network.int_nat_gw` | `global.env.cloud.network.int_nat_gw` |
| `global.cloud.type` | `global.env.cloud.name` |
| `global.env.long_name` | `global.env.name` |
| `global.env.server` | `global.env.kubernetes.server` (configured in `global.envs.<key>.kubernetes.server`) |
| `global.environment.name` | `global.env.cloud_short_name` |
| `global.environment.server` | `global.env.kubernetes.server` |
| `global.environment.short_name` | `global.env.short_name` |

The selected environment is still exposed to child charts as `global.env`. Update
application and environment overrides to use the new paths, for example:

```yaml
image:
  repository: '{{ printf "%s/%s" .Values.global.env.registry.url .Values.global.app.name }}'

hosts:
- host: 'api.{{ .Values.global.env.dns.domain }}'

destination:
  server: '{{ .Values.global.env.kubernetes.server }}'
```

The legacy `global.environment` compatibility object is no longer populated. Read
all environment attributes from `global.env`.

### 2. Move environment-specific values to `env.yaml`

Keep values that differ by deployed environment in that environment's `env.yaml`.
In particular, move alert receivers out of the root `envs.yaml`:

```yaml
repository:
  revision: '{{ .Values.global.repo.revision }}'

global:
  alerts:
    receivers:
    - name: default
      slackConfigs:
      - channel: '#alerts'
        useDefaults: true
```

Repeat this for every environment directory and for any environment template used
to create new directories.

Replace application `values` blocks that copied and extended the complete global
object:

```yaml
chart_apps:
  example:
    values: |
      global: {{ .Values.global | toYaml | nindent 4 }}
        access:
          teams: [admin, dev]
```

with `globalValues` containing only application-specific overrides:

```yaml
chart_apps:
  example:
    globalValues:
      access:
        roles:
        - admin
        - dev
```

### 3. Convert access control to users and roles

Define users separately for every environment:

```yaml
users:
  developer:
    name: developer@example.com
    roles: [dev]
  administrator:
    name: administrator@example.com
    roles: [admin]
```

Use wildcard users only when domain-wide access is intended:

```yaml
users:
  all:
    name: "*@example.com"
    roles: [dev]
```

### 4. Review generated external environments

Remove manually generated `externalEnvs` blocks that duplicate product
environments generated by the chart. Verify datasource UIDs and any templates that
iterate over `externalEnvs` before syncing.

### 5. Rebuild local dependencies

When `chart_deps` sources change, rebuild every parent chart that packages that
dependency. Rendering without this step can silently use an old `charts/*.tgz`
archive:

```bash
helm dependency update <chart>
```

Run it for application charts and infrastructure charts that directly depend on a
changed local chart. If `charts/*/charts` is ignored by Git, CI and deployment jobs
must run `helm dependency build` or `helm dependency update` in a clean checkout.

### 6. Validate before syncing

Render the root environments chart first:

```bash
helm dependency update charts/environments
helm lint charts/environments -f <path-to-envs.yaml>
helm template environments charts/environments -f <path-to-envs.yaml> > /tmp/environments.yaml
```

Check the rendered output before allowing Argo CD to prune resources:

* environment Application names still use the expected `cloud_short_name`;
* every generated `valueFiles` path exists;
* repository URL and revision are correct;
* DNS domains and external-dns providers match the old values;
* registry URLs and Kubernetes API servers match the old values;
* internal `externalEnvs` keys and domains are correct;
* no wildcard domain access was introduced unintentionally;
* child Application, release, Service, Redis, PostgreSQL, Loki and Prometheus names  remain unchanged.

Then render each environment chart with its generated global values and its environment `env.yaml`.
Do not enable automated sync or pruning until the rendered names and value-file paths have been compared with the currently managed Argo CD Applications.

## Postgres
Important note on deprecated K8s Endpoints
We swithced `Postgres-operator` `kubernetes_use_configmaps` to `True`. For clusters with replicas you cannot easily switch from using Endpoints to ConfigMaps without risking a split-brain scenario because Patroni would read DCS-related facts from both these resources at the same time during a rotation. There are two possible migration paths:

1. Migrate in-place
This migration path requires steps to be deployed separately:

* Scale in all your database clusters to only one primary pod. This can be achivied with the max_instances config option set to '1'. A config change requires an operator pod restart. Make sure every Postgres cluster is scaled in to one pod before proceeding.
* Change the operator config again and enable kubenertes_use_configmaps. Check if extra ConfigMaps ('-config' and '-failover') are created. It will also trigger a pod rotation and, since there's only the primary left, it will cause downtime.
* Revert step 1, so all clusters are scaled out again.
(Optional) Remove all the Endpoints the Postgres Operator has managed before. But they do not cause eny harm if you leave them.
* If you do not want to migrate all your clusters at once you can try working with multiple Postgres Operators instances that use different configs but have a CONTROLLER_ID specified. By annotating the Postgres manifest with different controller ids, you could move a single cluster through the migration steps mentioned above.

2. Migrate via standby clusters
To reduce impact during the migration one can also do the following steps:

* Set up a second Postgres Operator (+ CONTROLLER_ID specified) running with ConfigMaps
* Create standby clusters to all Postgres resources (or one by one). The standbys would then be managed by the second operator using the annotation with the corresponding controller ID. Ideally, also copy all secrets of the source cluster beforehand to avoid connection issues later (see docs).
* Stop writes on the source cluster and promote the standby cluster. Downtime depends mostly on the deployment time of your app to point to the new database cluster.

## Redis
Redis was migrated from the Spotahome Redis Operator to the Opstree Redis Operator.
This migration replaces the operator, CRDs, Redis custom resources, and generated
Redis Services. Treat it as a Redis cluster replacement unless the application has a
tested data migration path.

1. Decide how Redis data will be handled before changing operators or CRDs.

If Redis is used only as cache, document that cache loss is acceptable for the
application. If Redis data must be preserved, create a backup or export from the old
cluster before stopping the old operator or switching applications. For example, use
an application-specific export, `redis-cli --rdb`, or another tested Redis migration
procedure.

2. Check that new Redis resources do not conflict with existing Spotahome resources.
   Render the downstream chart before applying it:

```bash
helm dependency update <chart>
helm template <release-name> <chart> -n <namespace>
```

Use these placeholders when checking rendered names:

* `<operator-release>` is the Helm release that installs the Redis Operator chart,
  for example `redis-gcp-int`.
* `<app-release>` is the Helm release that installs Redis as an application
  dependency, for example `argocd-gcp-int`.
* The downstream dependency should use the `redis-operated` chart with alias
  `redis`. With that alias, Redis resource names use `<app-release>-redis-*`.
  If the chart is rendered directly without alias, names use
  `<release-name>-redis-operated-*` instead.

Expected main Opstree operator resources in the operator namespace:

* `Deployment/<operator-release>-redis-operator`
* `ServiceAccount/<operator-release>-redis-operator`
* `ClusterRole/<operator-release>-redis-operator`
* `ClusterRoleBinding/<operator-release>-redis-operator`
* `PodMonitor/<operator-release>-redis-operator`

For example, with operator release `redis-gcp-int`:

* `Deployment/redis-gcp-int-redis-operator`
* `ServiceAccount/redis-gcp-int-redis-operator`
* `ClusterRole/redis-gcp-int-redis-operator`
* `ClusterRoleBinding/redis-gcp-int-redis-operator`
* `PodMonitor/redis-gcp-int-redis-operator`

Expected main Opstree Redis resources in the application namespace:

* `RedisReplication/<app-release>-redis-cluster`
* `RedisSentinel/<app-release>-redis-sentinel`
* `StatefulSet/<app-release>-redis-cluster`
* `StatefulSet/<app-release>-redis-sentinel-sentinel`
* `Pod/<app-release>-redis-cluster-0..N`
* `Pod/<app-release>-redis-sentinel-sentinel-0..N`
* `ServiceMonitor/<app-release>-redis-cluster`
* `ServiceMonitor/<app-release>-redis-sentinel`

For example, with application release `argocd-gcp-int`:

* `RedisReplication/argocd-gcp-int-redis-cluster`
* `RedisSentinel/argocd-gcp-int-redis-sentinel`
* `StatefulSet/argocd-gcp-int-redis-cluster`
* `StatefulSet/argocd-gcp-int-redis-sentinel-sentinel`
* `Pod/argocd-gcp-int-redis-cluster-0..N`
* `Pod/argocd-gcp-int-redis-sentinel-sentinel-0..N`
* `ServiceMonitor/argocd-gcp-int-redis-cluster`
* `ServiceMonitor/argocd-gcp-int-redis-sentinel`

Expected main Opstree Services created by the operator:

* `Service/<app-release>-redis-cluster`
* `Service/<app-release>-redis-cluster-additional`
* `Service/<app-release>-redis-cluster-headless`
* `Service/<app-release>-redis-cluster-master`
* `Service/<app-release>-redis-cluster-metrics`
* `Service/<app-release>-redis-cluster-replica`
* `Service/<app-release>-redis-sentinel-sentinel`
* `Service/<app-release>-redis-sentinel-sentinel-additional`
* `Service/<app-release>-redis-sentinel-sentinel-headless`
* `Service/<app-release>-redis-sentinel-sentinel-metrics`

For example, with application release `argocd-gcp-int`:

* `Service/argocd-gcp-int-redis-cluster`
* `Service/argocd-gcp-int-redis-cluster-additional`
* `Service/argocd-gcp-int-redis-cluster-headless`
* `Service/argocd-gcp-int-redis-cluster-master`
* `Service/argocd-gcp-int-redis-cluster-metrics`
* `Service/argocd-gcp-int-redis-cluster-replica`
* `Service/argocd-gcp-int-redis-sentinel-sentinel`
* `Service/argocd-gcp-int-redis-sentinel-sentinel-additional`
* `Service/argocd-gcp-int-redis-sentinel-sentinel-headless`
* `Service/argocd-gcp-int-redis-sentinel-sentinel-metrics`

Applications that connect directly to Redis should use the Redis master Service:

* `Service/<app-release>-redis-cluster-master`

Old Spotahome resources usually have different prefixes, for example `rfr-*`,
`rfs-*`, and `rfrm-*`. If any old and new resource names overlap in the target
namespace, stop and override the new chart names before applying.

3. Replace Redis Operator CRDs.

Install the Opstree Redis Operator CRDs before applying new Redis resources.
Do not delete the old Spotahome CRDs before old Spotahome Redis resources are
removed. Kubernetes needs the old CRDs to manage and delete existing old custom
resources cleanly.

4. Remove the old Spotahome Redis Operator and deploy the new Opstree Redis
   Operator.

Stop the old operator first, then install and sync the new operator chart. Verify
that the new operator pod is running before creating Redis custom resources.

5. Create the new Redis clusters.

Enable the new Redis chart in downstream values and keep only overrides that differ
from this chart's defaults. Do not copy old Spotahome values such as:

```yaml
redis:
  auth:
    secretPath: redis
  redisServiceMonitor: {}
  sentinelServiceMonitor: {}
```

Create `RedisSentinel` only after `RedisReplication` is created and healthy. The
sentinel resource references the replication resource by name, so applying both at
the same time can fail or reconcile incorrectly if the replication cluster is not
ready yet.

After sync, verify that the new `RedisReplication`, `RedisSentinel`, Redis pods, and
Redis Services are created and healthy.

6. Migrate data and switch applications to the new Redis clusters.

There is no automatic migration from Spotahome Redis to Opstree Redis in this chart.
Choose one of these paths per application:

* If Redis is used only as cache, accept cache loss and switch the application to
  the new Redis master Service.
* If Redis data must be preserved, migrate it explicitly before switching traffic,
  for example with an application-specific export/import, `redis-cli --rdb`, or a
  controlled key copy process.

Applications that connect directly to Redis should use:

* `REDIS_HOST=<app-release>-redis-cluster-master`
* `REDIS_PORT=6379`
* `REDIS_PASSWORD` from the Redis password Secret

Applications that use Sentinel must be pointed to the new Opstree Sentinel Service.
Do not point `REDIS_SENTINEL_HOST` to the Redis master Service.

The Sentinel Service name is based on the Redis sentinel name:

* `Service/<app-release>-redis-sentinel-sentinel`

Typical Sentinel client settings:

* `REDIS_SENTINEL_HOST=<app-release>-redis-sentinel-sentinel`
* `REDIS_SENTINEL_PORT=26379`
* `REDIS_SENTINEL_NAME=mymaster`
* `REDIS_SENTINEL_PASSWORD` from the Redis password Secret

7. Remove old Redis resources manually.

After applications are switched and verified, delete the old Spotahome Redis custom
resources and generated objects. Then delete the old Spotahome CRDs manually when no
old Redis resources remain.

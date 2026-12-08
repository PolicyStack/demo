# PolicyStack lab

A self-paced lab for [PolicyStack](https://github.com/PolicyStack/PolicyStack) on the Red Hat Demo Platform (RHDP). The learner installs PolicyStack on a fresh OpenShift cluster exactly as the [installation guide](https://policystk.io/2.1/start/install/) describes, and configures it from Git. When the order includes an AWS open environment, the learner also builds a second cluster on AWS from one fleet file and destroys it again. About five hours with the second cluster, most of it self-paced, since the cluster build runs in the background.

Nothing is preinstalled for the learner beyond what the guide needs: a Git server, a terminal and the guide itself. ACM and PolicyStack are installed by the learner.

## Ordering

Each learner needs one **Field Content CI** order: repository `https://github.com/PolicyStack/demo.git`, revision a lab release tag (`lab-X.Y.Z`), path `deploy/bootstrap`, **Deploy Showroom** ticked.

The open environment option decides which guide the learner gets:

| Open environment | Guide |
|---|---|
| Ticked, on AWS | 17 modules. The hub also builds, configures, pins and destroys a second cluster, `aws-sno-1`, a single-node cluster in the order's AWS sandbox. The order passes the sandbox's keys, region and Route 53 domain to Showroom as `aws_access_key_id`, `aws_secret_access_key`, `aws_default_region` and `aws_route53_domain` |
| Not ticked | 13 modules, the hub only. The second-cluster modules are left out of the navigation and the rest are renumbered |

The guide switches on `aws_access_key_id` alone (`content/modules/ROOT/partials/modules.adoc`), so never give the AWS attributes a default in `content/antora.yml`. Showroom shows every attribute on its pages: in the AWS guide that includes the sandbox's access keys.

The path is required. Left blank, the order renders `field-content` with an empty `path`, and Argo CD rejects it with `spec.source.repoURL and either spec.source.path or spec.source.chart are required`. To fix an order without reordering: `oc patch application field-content -n openshift-gitops --type merge -p '{"spec":{"source":{"path":"deploy/bootstrap"}}}'`.

Order from a tag, never `main`: Argo CD keeps each lab in sync with the revision it was ordered at, so a change to `deploy/` on `main` would reach every running lab and can restart the learner's workstation.

One learner per cluster. A cluster runs one MultiClusterHub, and the install chart's objects have fixed names.

## What the order deploys

RHDP's `field-content` Application renders `deploy/bootstrap`, which creates only what the default OpenShift GitOps controller may create:

| Object | Why |
|---|---|
| Namespace, CatalogSource, OperatorGroup and Subscription `gitea-operator` | The Gitea operator, as RHDP's `ocp4_workload_gitea_operator` installs it (catalog v2.1.0) |
| Role and RoleBinding `argocd-gitea` in `gitea`, RoleBinding `argocd-admin` in `workstation` | Let the controller create the Gitea CR and the workstation. Nothing cluster-wide |
| Secret `cluster-admin` in `workstation` | The order's `deployer.apiUrl`, `openshift.adminUsername` and `openshift.adminPassword`, which the workstation reads as environment variables so module 1 logs in with one `oc login` command. Rendered only when the order passes the password; without it the learner copies a token from the console |
| Application `policystack-lab` | Syncs `deploy/lab` with retries. The Gitea CRD exists only after OLM installs the operator, and `field-content` never retries |

`deploy/lab` holds the Gitea instance (user `lab-user`, password in the CR status) and the workstation: RHDP's Showroom terminal image with `make` added, a 10Gi home, opened in Showroom's **Workstation** tab.

The workstation's Route has no login of its own, the same as Showroom's built-in terminal. With Secret `cluster-admin` in its environment, anyone with the URL can read the cluster administrator's password from the moment the lab deploys, and has the learner's cluster-admin session once they run `oc login`, until the environment is retired. The password is already in the `field-content` Application's values and the order's provisioning log.

## Repository

| Path | What |
|---|---|
| `site.yml`, `ui-config.yml`, `content/` | The Showroom guide (Antora). RHDP requires these at the root |
| `content/antora.yml` | Lab attributes. `ps_start_version` is the PolicyStack release the learner installs; `ps_version` is the release module 13 updates to |
| `content/modules/ROOT/examples/` | Every file the learner writes, included by the pages and validated by CI |
| `deploy/bootstrap/` | Helm chart the order's path points at |
| `deploy/lab/` | Plain manifests: Gitea and the workstation |
| `.github/workflows/ci.yml` | Lints the charts, builds the guide with Showroom's Antora image, and runs the learner's path through the real launcher and validator |

Build the guide locally:

```sh
podman run --rm -v "$PWD:/antora:z" -w /antora --entrypoint antora quay.io/rhpds/antora:v1.3.0 --log-failure-level=warn site.yml
```

## Keeping the lab current

For each PolicyStack release, by hand:

1. Open a PR that sets `ps_version` in `content/antora.yml` to the new release. Module 13 then runs a real update from `ps_start_version`. Within a major that is enough, unless the release changes what the launcher writes or the install steps: modules 2 to 5 follow the install of `ps_start_version`, so raise it too. Across a major, or past a release that ships an `upgrades/` step with `stop: true`, the launcher refuses the update (`required stop`): raise `ps_start_version` to the new release as well, and update the pages to match.
2. Read the release notes and diff what the guide follows: `git diff <old>..<new> -- docs/start/install.md docs/reference/install.md docs/guides/lifecycle.md docs/guides/operators.md docs/guides/upgrading.md docs/reference/launcher.md docs/reference/fleet.md mise.toml tools/policystack/ install/ lifecycle/ stack/{acm,gitops,user-monitoring,pipelines,compliance}/`.
3. CI must pass: the `lab-path` job installs `ps_start_version` and validates every file the guide shows.
4. Run one order end to end, then tag `lab-X.Y.Z`.

To start learners on the new release, raise `ps_start_version` to it as well.

Infrastructure pins are bumped by hand, each with one test order: the terminal and `s2i-base` image digests in `deploy/lab/workstation.yaml`, the Gitea catalog digest in `deploy/bootstrap/values.yaml` and `giteaImageTag` in `deploy/lab/gitea.yaml`.

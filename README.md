# PolicyStack lab

A self-paced lab for [PolicyStack](https://github.com/PolicyStack/PolicyStack) on the Red Hat Demo Platform (RHDP). The learner installs PolicyStack on a fresh OpenShift cluster exactly as the [installation guide](https://policystk.io/2.1/start/install/) describes, configures it from Git, builds a second cluster, `hcp-1`, from one fleet file as a hosted cluster on the hub's own OpenShift Virtualization, and destroys it again. The cluster build runs in the background while the learner works through later modules.

Nothing is preinstalled for the learner beyond what the guide needs: a Git server, a terminal and the guide itself. ACM and PolicyStack are installed by the learner.

## Ordering

Each learner needs one RHDP order, **Field Content CI**: repository `https://github.com/PolicyStack/demo.git`, revision: a lab release tag (`lab-X.Y.Z`), path `deploy/bootstrap`, **Deploy Showroom** ticked. No cloud account: the second cluster runs on the hub.

The path is required. Left blank, the order renders `field-content` with an empty `path`, and Argo CD rejects it with `spec.source.repoURL and either spec.source.path or spec.source.chart are required`. To fix an order without reordering: `oc patch application field-content -n openshift-gitops --type merge -p '{"spec":{"source":{"path":"deploy/bootstrap"}}}'`.

Order from a tag, never `main`: Argo CD keeps each lab in sync with the revision it was ordered at, so a change to `deploy/` on `main` would reach every running lab and can restart the learner's workstation.

One learner per cluster. A cluster runs one MultiClusterHub, and the install chart's objects have fixed names.

### What the order's cluster must have

In module 6 the learner turns on two PolicyStack elements on the hub, `virtualization` (OpenShift Virtualization) and `metallb` (MetalLB), then has HyperShift build `hcp-1` there: its control plane as pods in `clusters-hcp-1`, its two workers as VMs. The order must land on infrastructure that supports this:

| Need | Why |
|---|---|
| Nodes that can run VMs | OpenShift Virtualization must reach `Available` and schedule the worker VMs. On RHDP the hub's nodes are VMs themselves, so the workers run nested |
| A default StorageClass | etcd and the worker VMs' root disks are PVCs on it |
| Free capacity beyond the base lab | Roughly 8-10 vCPU, 30 GiB of memory and 80 GiB of storage for the two workers (2 vCPU, 8 GiB memory, 32 GiB disk each, HyperShift's defaults), the single-replica control plane, and the two operators. An estimate, not yet measured on an order |
| `lb_range` unused on the node network | `lb_range` in `content/antora.yml` is the MetalLB pool that gives `hcp-1`'s API server its address. It must be addresses on the order's node network that nothing else uses. It is set to `10.10.10.200-10.10.10.210`, on the `10.10.10.0/24` network of RHDP's OpenShift Virtualization infrastructure; change it if the catalog item moves to another network |

Hosted control planes are on by default in ACM, so nothing else is needed. The learner patches the hub's IngressController to admit wildcard routes, for `hcp-1`'s `*.apps.hcp-1.<hub apps domain>`, which restarts the hub's router pods once.

## What the order deploys

RHDP's `field-content` Application renders `deploy/bootstrap`, which creates only what the default OpenShift GitOps controller may create:

| Object | Why |
|---|---|
| Namespace, CatalogSource, OperatorGroup and Subscription `gitea-operator` | The Gitea operator, as RHDP's `ocp4_workload_gitea_operator` installs it (catalog v2.1.0) |
| Role and RoleBinding `argocd-gitea` in `gitea`, RoleBinding `argocd-admin` in `workstation` | Let the controller create the Gitea CR, Gitea's Route and the workstation. Nothing cluster-wide |
| Secret `cluster-admin` in `workstation` | The order's `deployer.apiUrl`, `openshift.adminUsername` and `openshift.adminPassword`, which the workstation reads as environment variables so module 1 logs in with one `oc login` command. Rendered only when the order passes the password; without it the learner copies a token from the console |
| ClusterRole and ClusterRoleBinding `argocd-kubeletconfig`, KubeletConfigs `max-pods-master` and `max-pods-worker` | Raises the pods per node from OpenShift's 250 to `maxPods` (500), Red Hat's figure for clusters that host control planes, because each hosted cluster runs its control plane as pods on the hub. One per built-in pool, so it works on single-node OpenShift (the node is in `master`) and on multi-node clusters. Synced last: the Machine Config Operator reboots every node once right after the order, and on single-node OpenShift the whole lab is down until the node is back. The grant lets the controller manage KubeletConfigs and nothing else |
| Application `policystack-lab` | Syncs `deploy/lab` with retries. The Gitea CRD exists only after OLM installs the operator, and `field-content` never retries |

`deploy/lab` holds the Gitea instance (user `lab-user`, password in the CR status), its Route without `X-Frame-Options` so Showroom's **Gitea** tab can frame it, and the workstation: RHDP's Showroom terminal image with `make` added, a 10Gi home, opened in Showroom's **Workstation** tab.

The guide's **Run** button (`role=execute` on a `[source,bash]` block) cannot reach the Workstation tab by itself: Showroom's theme types into the terminal through the frame's DOM, and the workstation is another origin. `supplemental-ui/js/lab-run.js` posts the block to the workstation instead. There, `run.html` in `deploy/lab/workstation.yaml` accepts it only from a page on the cluster's apps domain, pastes it and presses Enter. An initContainer appends `run.html` to the page the image's own ttyd serves, and ttyd serves that copy through `-I`, passed in `RUNCOMMAND`. Leave `role=execute` off blocks the learner must edit first, alternatives to another block, and repairs for one specific failure.

The workstation's Route has no login of its own, the same as Showroom's built-in terminal. With Secret `cluster-admin` in its environment, anyone with the URL can read the cluster administrator's password from the moment the lab deploys, and has the learner's cluster-admin session once they run `oc login`, until the environment is retired. The password is already in the `field-content` Application's values and the order's provisioning log.

## Repository

| Path | What |
|---|---|
| `site.yml`, `ui-config.yml`, `content/` | The Showroom guide (Antora). RHDP requires these at the root |
| `supplemental-ui/` | Additions to Showroom's theme: the Run button for the Workstation tab and the runnable blocks' colour |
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
2. Read the release notes and diff what the guide follows: `git diff <old>..<new> -- docs/start/install.md docs/reference/install.md docs/guides/lifecycle.md docs/reference/lifecycle.md docs/elements/compliance.md docs/guides/operators.md docs/guides/upgrading.md docs/reference/launcher.md docs/reference/fleet.md docs/develop/elements.md mise.toml tools/policystack/ tools/sample-element/ tools/create-element.sh tools/doc-generator.py install/ lifecycle/ stack/{acm,gitops,user-monitoring,virtualization,metallb,pipelines,compliance}/`.
3. CI must pass: the `lab-path` job installs `ps_start_version` and validates every file the guide shows.
4. Run one order end to end, then tag `lab-X.Y.Z`.

To start learners on the new release, raise `ps_start_version` to it as well.

Infrastructure pins are bumped by hand, each with one test order: the terminal and `s2i-base` image digests in `deploy/lab/workstation.yaml`, the Gitea catalog digest in `deploy/bootstrap/values.yaml` and `giteaImageTag` in `deploy/lab/gitea.yaml`. After a terminal image bump, check that the pod log shows `custom index.html: /opt/ttyd/index.html` and that **Run** still works: the `-I` in `RUNCOMMAND` relies on the image's `runttyd` expanding it unquoted.

# PolicyStack lab

A self-paced lab for [PolicyStack](https://github.com/PolicyStack/PolicyStack) on the Red Hat Demo Platform (RHDP). The learner installs PolicyStack on a fresh OpenShift cluster exactly as the [installation guide](https://policystk.io/2.1/start/install/) describes, configures it from Git, builds a second cluster, `hcp-1`, from one fleet file as a hosted cluster on the hub's own OpenShift Virtualization, and destroys it again. The cluster build runs in the background while the learner works through later modules.

Nothing is preinstalled for the learner beyond what the guide needs: a Git server, a terminal and the guide itself. ACM and PolicyStack are installed by the learner.

## Ordering

<!-- x-release-please-start-version -->
Each learner needs one RHDP order, **Field Content CI**: repository `https://github.com/PolicyStack/demo.git`, revision `lab-2.1.2` (the [latest release](https://github.com/PolicyStack/demo/releases/latest)), path `deploy/bootstrap`, **Deploy Showroom** ticked. No cloud account: the second cluster runs on the hub.
<!-- x-release-please-end -->

The path is required. Left blank, the order renders `field-content` with an empty `path`, and Argo CD rejects it with `spec.source.repoURL and either spec.source.path or spec.source.chart are required`. To fix an order without reordering: `oc patch application field-content -n openshift-gitops --type merge -p '{"spec":{"source":{"path":"deploy/bootstrap"}}}'`.

Order from a tag, never `main`: Argo CD keeps each lab in sync with the revision it was ordered at, so a change to `deploy/` on `main` would reach every running lab and can restart the learner's workstation. Tags never move, for the same reason. The lab's version is its own: the PolicyStack release a tag installs is `ps_start_version` in its `content/antora.yml`.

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
| Namespace, CatalogSource, OperatorGroup and Subscription `gitea-operator` | The Gitea operator, as RHDP's `ocp4_workload_gitea_operator` installs it (its own catalog image) |
| Role and RoleBinding `argocd-gitea` in `gitea`, RoleBinding `argocd-admin` in `workstation` | Let the controller create the Gitea CR, its password Secret, Gitea's Route and the workstation. Nothing cluster-wide |
| Secrets `cluster-admin` in `workstation` and `gitea-user-password` in `gitea` | The order's `deployer.apiUrl`, `openshift.adminUsername` and `openshift.adminPassword`. The workstation reads `cluster-admin` as environment variables, so module 1 logs in with one `oc login` command and `ship` has `GITEA_PASSWORD`. The Gitea CR reads `gitea-user-password`, so `lab-user`'s Gitea password is the cluster administrator's and the guide shows one password, Showroom's `openshift_cluster_admin_password`, for both. All three values are required: the chart fails to render without them |
| ClusterRole and ClusterRoleBinding `argocd-kubeletconfig`, KubeletConfigs `max-pods-master` and `max-pods-worker` | Raises the pods per node from OpenShift's 250 to `maxPods` (500), Red Hat's figure for clusters that host control planes, because each hosted cluster runs its control plane as pods on the hub. One per built-in pool, so it works on single-node OpenShift (the node is in `master`) and on multi-node clusters. Synced last: the Machine Config Operator reboots every node once right after the order, and on single-node OpenShift the whole lab is down until the node is back. The grant lets the controller manage KubeletConfigs and nothing else |
| Application `policystack-lab` | Syncs `deploy/lab` with retries. The Gitea CRD exists only after OLM installs the operator, and `field-content` never retries |

`deploy/lab` holds the Gitea instance (user `lab-user`, password from Secret `gitea-user-password`), its Route without `X-Frame-Options` so Showroom's **Gitea** tab can frame it, and the workstation: RHDP's Showroom terminal image with `make` added, a 10Gi home, opened in Showroom's **Workstation** tab.

The guide's **Run** button (`role=execute` on a `[source,bash]` block) cannot reach the Workstation tab by itself: Showroom's theme types into the terminal through the frame's DOM, and the workstation is another origin. `supplemental-ui/js/lab-run.js` posts the block to the workstation instead. There, `run.html` in `deploy/lab/workstation.yaml` accepts it only from a page on the cluster's apps domain, pastes it and presses Enter. An initContainer appends `run.html` to the page the image's own ttyd serves, and ttyd serves that copy through `-I`, passed in `RUNCOMMAND`. Leave `role=execute` off blocks the learner must edit first, alternatives to another block, and repairs for one specific failure.

The workstation's Route has no login of its own, the same as Showroom's built-in terminal. With Secret `cluster-admin` in its environment, anyone with the URL can read the cluster administrator's password from the moment the lab deploys, and has the learner's cluster-admin session once they run `oc login`, until the environment is retired. The password is already in the `field-content` Application's values and the order's provisioning log. Gitea's public Route accepts the same password for `lab-user`, so a guessed Gitea password is the cluster administrator's too.

## Repository

| Path | What |
|---|---|
| `site.yml`, `ui-config.yml`, `content/` | The Showroom guide (Antora). RHDP requires these at the root |
| `supplemental-ui/` | Additions to Showroom's theme: the Run button for the Workstation tab and the runnable blocks' colour |
| `content/antora.yml` | Lab attributes. `ps_start_version` is the PolicyStack release the learner installs; `ps_version` is the release module 14 updates to |
| `content/modules/ROOT/examples/` | Every file the learner writes, included by the pages and validated by CI |
| `deploy/bootstrap/` | Helm chart the order's path points at |
| `deploy/lab/` | Plain manifests: Gitea and the workstation |
| `.github/workflows/ci.yml` | Lints the charts, builds the guide with Showroom's Antora image, runs the learner's path through the real launcher and validator, then opens the release PR |
| `.github/workflows/pr-title.yml` | Requires a Conventional Commit PR title, which becomes the squash commit and sets the release |
| `.release-please/`, `renovate.json` | Releases and dependency updates ([Releasing](#releasing)) |

Build the guide locally:

```sh
podman run --rm -v "$PWD:/antora:z" -w /antora --entrypoint antora quay.io/rhpds/antora:v1.3.0 --log-failure-level=warn site.yml
```

## Releasing

[release-please](https://github.com/googleapis/release-please) cuts every release, the same way as in [PolicyStack](https://policystk.io/latest/contributing/#releases). PRs are squash-merged, and the PR title, a Conventional Commit, becomes the commit that decides the release:

| PR title | Release | For |
|---|---|---|
| `feat: ...` | Minor, `lab-2.1.0` to `lab-2.2.0` | A new or changed module, a new PolicyStack release |
| `fix: ...`, `docs: ...` | Patch, `lab-2.1.0` to `lab-2.1.1` | A guide correction, a `deploy/` fix or image bump |
| `feat!: ...` | Major, `lab-2.1.0` to `lab-3.0.0` | A change to how the lab is ordered |
| `chore`, `ci`, `test`, `refactor`, `build` | None | This README, CI, anything a learner never sees |

`docs` releases here, unlike PolicyStack: the guide is what the lab ships. Changes only under `.github/` or `.release-please/` never release, whatever the title.

On each push to `main`, after CI passes, release-please opens or updates one PR, `chore(main): release lab X.Y.Z`, with the changelog. To release:

1. Order the lab with that PR's branch, `release-please--branches--main--components--lab`, as the revision, and run it end to end. Merge nothing else into `main` meanwhile: each merge updates the branch, and the running test lab with it.
2. Merge the release PR. release-please tags `lab-X.Y.Z`, creates the GitHub release and marks it **Latest**, and updates the order line above.

A release found broken is fixed forward with the next patch. Never move or delete a tag: running labs follow it.

### Keeping the lab current

[Renovate](https://docs.renovatebot.com/) opens the update PRs, weekly, from the PolicyStack organization's preset:

| PR | Title type | What to check |
|---|---|---|
| A new PolicyStack release in `ps_version`, an hour after its tag | `feat` | CI's `lab-path` runs module 14's update to it, before module 15. Read the release notes and diff what the guide follows (below) |
| Image digests and patch releases in `deploy/` | `fix` | One test order, the release's own |
| GitHub Actions | `chore` | CI passes |

A PolicyStack major, and a minor or major of the terminal image, Gitea or its catalog, waits for approval in the **Dependency Dashboard** issue: each needs pages or a test order changed with it.

The rest is by hand:

- **`ps_start_version` and `ps_docs`**, the release the learner installs and its docs. Modules 2 to 5 follow its install, and `examples/03` copies what the launcher writes. Raise both to the newest release, with the docs links in this README's first paragraph and the first lines of `examples/03/values/clusters/demo-hub.yaml`, when `lab-path`'s update fails on Renovate's `ps_version` PR (a release with a `stop: true` upgrade step, or one the update cannot reach as the guide is written; a 404 for `policystack-validator` only needs a re-run), across a major, or when a release changes what the launcher writes or the install steps.
- **What the guide follows**, on every PolicyStack bump: `git diff <old>..<new> -- docs/start/install.md docs/reference/install.md docs/guides/lifecycle.md docs/reference/lifecycle.md docs/elements/compliance.md docs/guides/operators.md docs/guides/upgrading.md docs/reference/launcher.md docs/reference/fleet.md docs/develop/elements.md mise.toml tools/policystack/ tools/sample-element/ tools/create-element.sh tools/doc-generator.py install/ lifecycle/ stack/{acm,gitops,user-monitoring,virtualization,metallb,pipelines,compliance}/`.
- **The Antora image** in `ci.yml` follows the one Showroom builds with, not the newest tag.
- **After a terminal image bump**, check in the test order that the pod log shows `custom index.html: /opt/ttyd/index.html` and that **Run** still works: the `-I` in `RUNCOMMAND` relies on the image's `runttyd` expanding it unquoted.

### Repository settings

Set once, by an organization admin:

- **General**: allow squash merging only, with the PR title as the commit message. A merge commit counts a PR's title twice in the changelog.
- **Rulesets**: on `main`, require a PR and the checks `charts`, `guide`, `lab-path` and `pr-title`, and block force pushes. On tags `lab-*`, block updates and deletions with no bypass.
- **Environment `release`**: deployment branches `main` only, with the release App's `RELEASE_APP_CLIENT_ID` variable and `RELEASE_APP_PRIVATE_KEY` secret, as in PolicyStack. Add this repository to the App's and to Renovate's repository access.

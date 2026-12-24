# Secure Kubernetes Lab

A small Kubernetes cluster built to be attacked. Every change runs a pipeline that builds the cluster from scratch, deploys an app, tries seven attacks and checks that each one is stopped.

## The attacks

| Attack | What stops it | Expected |
|---|---|---|
| Run a privileged container | Pod Security Standards (restricted) | Refused |
| Deploy an image from an untrusted registry | Kyverno registry allowlist | Refused |
| Deploy an unsigned image | Kyverno signature check (Sigstore, keyless) | Refused |
| Reach the database from an unapproved pod | Network policy | Blocked |
| Send data out to the internet | Network policy, default deny | Blocked |
| Read the database password | RBAC, least privilege | Denied |
| Open a shell inside a container | Falco runtime detection | Alert raised |

Before attacking, the script proves the app works: the web page loads, the web app reaches the database and it can read its own settings. That way a "blocked" result can't come from a broken app.

The latest results are in the summary of each [pipeline run](../../actions/workflows/pipeline.yml).

## How it works

```
push to main
  └─ Lint and policy tests     shellcheck, kubeconform, Kyverno unit tests
  └─ Build, scan and sign      build images → Trivy scan → keyless Cosign signature
  └─ Build and attack          kind cluster → Calico, Kyverno, Falco → app → attacks
```

Only images that pass the vulnerability scan get signed, and the cluster only runs signed images. So only scanned images can run.

| Layer | Tool | Job |
|---|---|---|
| Network | Calico | Enforces network policies |
| Admission | Pod Security Standards | Refuses risky pod settings |
| Admission | Kyverno | Allows only this repo's images, signed by this repo's pipeline |
| Identity | RBAC | Each app gets only the access it needs |
| Runtime | Falco | Alerts on suspicious activity inside containers |
| Supply chain | Trivy, Cosign | Scans and signs every image |

## Run it yourself

You need Docker, [kind](https://kind.sigs.k8s.io/), kubectl and Helm.

```bash
make up       # build the cluster and deploy everything (about 5 minutes)
make attack   # try to break it
make down     # delete the cluster
```

On an existing cluster that already enforces network policies (for example a kubeadm lab with Calico), use `make lab` instead of `make up`.

## What's here

| Folder | Contents |
|---|---|
| `cluster/` | The kind cluster definition |
| `images/` | The web app and database images |
| `app/` | Namespaces, deployments, RBAC and network policies |
| `policies/` | Kyverno policies and their unit tests |
| `detection/` | Falco settings and the custom detection rule |
| `attacks/` | The attack script |
| `scripts/` | Setup scripts and pinned versions |
| `docs/` | Design choices and what would change in production |

## Security of the pipeline itself

- GitHub Actions are pinned to exact commits, and every downloaded tool is checked against a known checksum.
- Each job starts with no permissions and asks for only what it needs.
- Image signing is keyless, so there is no signing key to store or leak.
- No passwords or keys are stored in this repository. The database password is generated inside the cluster at deploy time.

See [docs/design.md](docs/design.md) for the reasoning behind each choice.

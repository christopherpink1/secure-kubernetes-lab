# Design choices

## Why these controls

**Pod Security Standards (restricted).** Built into Kubernetes, so there is nothing extra to run. It refuses privileged containers, root users, host access and added Linux capabilities, which are the usual first steps in escaping a container.

**Default-deny network policies.** Every pod starts with no network access in or out. Only three paths are opened: DNS, anyone to the web app, and the web app to the database. A compromised pod can't reach the database or send data to the internet.

**Registry allowlist and signature check.** The allowlist stops images from unknown places. The signature check goes further: an image from this repo's own registry still won't run unless this repo's pipeline signed it on `main`. Someone with push access to the registry can't get an image into the cluster.

**Keyless signing.** Cosign signs with a short-lived certificate tied to the GitHub Actions run. The signature is recorded in Sigstore's public transparency log. There is no private key to protect.

**Scan before signing.** Trivy scans each image for critical vulnerabilities that have a fix. Only images that pass get signed.

**Least-privilege RBAC.** Service accounts don't mount API tokens, and the web app's account can read one config map and nothing else.

**Runtime detection.** Prevention can fail, so Falco watches what containers do. A custom rule raises an alert when anyone opens a shell inside an app container, because the apps never need one.

## What I left out, and why

**A service mesh with mutual TLS.** It would encrypt traffic between pods and verify identities, but it adds a lot of moving parts for a two-service app. Network policies already limit who can talk to whom.

**Secrets from an external manager.** The database password is a Kubernetes secret created at deploy time. In production it would come from a manager such as AWS Secrets Manager or Vault.

## What I'd change in production

- A managed cluster such as Amazon EKS, with private API access and audit logs turned on.
- Falco alerts sent to a SIEM and an on-call rotation instead of pod logs.
- Images pinned by digest and updated by Dependabot, not tracked by tag.
- An external secrets manager and encryption of secrets at rest with a managed key.
- Separate clusters or node pools for different trust levels.

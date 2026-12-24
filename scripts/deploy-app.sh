#!/usr/bin/env bash
# Deploys the sample app: a web front end and a Redis database.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib.sh

kubectl apply -f app/namespaces.yaml

# The database password is random and lives only in the cluster.
if ! kubectl -n db get secret db-credentials >/dev/null 2>&1; then
  kubectl -n db create secret generic db-credentials \
    --from-literal=REDIS_PASSWORD="$(openssl rand -hex 24)" >/dev/null
fi

# Kyverno needs a moment after install before it enforces policies.
# Wait until an untrusted image is refused, so the app never starts unprotected.
echo "Waiting for the image policies to take effect..."
for i in $(seq 1 36); do
  out=$(restricted_pod policy-check web docker.io/library/busybox:1.37 | kubectl apply --dry-run=server -f - 2>&1 || true)
  if grep -q restrict-image-registries <<<"$out"; then
    break
  fi
  if [[ $i == 36 ]]; then echo "Policies are not being enforced. Stopping."; exit 1; fi
  sleep 5
done

kubectl apply -f app/network-policies.yaml -f app/db.yaml -f app/web.yaml
kubectl -n db rollout status deployment/db --timeout=300s
kubectl -n web rollout status deployment/web --timeout=300s
echo
echo "App deployed."

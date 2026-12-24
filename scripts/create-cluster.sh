#!/usr/bin/env bash
# Creates the local kind cluster.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/versions.env

if grep -qx "$CLUSTER_NAME" <<<"$(kind get clusters 2>/dev/null)"; then
  echo "Cluster '$CLUSTER_NAME' already exists."
else
  kind create cluster --name "$CLUSTER_NAME" --config cluster/kind.yaml --wait 0s
fi
kubectl config use-context "kind-$CLUSTER_NAME" >/dev/null

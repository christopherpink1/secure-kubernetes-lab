#!/usr/bin/env bash
# Installs the security stack: Calico (network policy), Kyverno (admission
# policy) and Falco (runtime detection), then the policies themselves.
#   SKIP_CNI=1    use the cluster's existing network plugin (for a home lab)
#   SKIP_FALCO=1  leave out runtime detection
# In GitHub Codespaces, Falco is left out: it needs access to the host's kernel.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/versions.env

step() { printf '\n== %s\n' "$*"; }

if [[ "${SKIP_CNI:-0}" != 1 ]]; then
  step "Calico $CALICO_VERSION"
  kubectl apply -f "https://raw.githubusercontent.com/projectcalico/calico/$CALICO_VERSION/manifests/calico.yaml" >/dev/null
  kubectl -n kube-system rollout status daemonset/calico-node --timeout=300s
  kubectl -n kube-system rollout status deployment/calico-kube-controllers --timeout=300s
fi
kubectl wait --for=condition=Ready nodes --all --timeout=300s

step "Kyverno $KYVERNO_VERSION"
kubectl apply --server-side -f "https://github.com/kyverno/kyverno/releases/download/$KYVERNO_VERSION/install.yaml" >/dev/null
kubectl -n kyverno wait --for=condition=Available deployment --all --timeout=300s

step "Policies"
# Kyverno reports ready a little before its webhook has a certificate,
# so keep trying for up to 5 minutes.
for i in $(seq 1 30); do
  if kubectl apply -f policies/restrict-image-registries.yaml -f policies/verify-image-signatures.yaml; then
    break
  fi
  if [[ $i == 30 ]]; then echo "Kyverno never became ready. Stopping."; exit 1; fi
  echo "Kyverno isn't ready yet. Trying again in 10 seconds..."
  sleep 10
done

if [[ "${CODESPACES:-}" == true && -z "${SKIP_FALCO:-}" ]]; then
  echo
  echo "Codespaces detected: skipping Falco, which needs direct access to a Linux kernel."
  SKIP_FALCO=1
fi

if [[ "${SKIP_FALCO:-0}" != 1 ]]; then
  step "Falco chart $FALCO_CHART_VERSION"
  helm repo add falcosecurity https://falcosecurity.github.io/charts --force-update >/dev/null
  helm upgrade --install falco falcosecurity/falco --version "$FALCO_CHART_VERSION" \
    --namespace falco --create-namespace --values detection/falco-values.yaml --wait --timeout 10m
fi

echo
echo "Security stack installed."

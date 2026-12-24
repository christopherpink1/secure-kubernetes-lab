#!/usr/bin/env bash
# Installs kind, checked against its published checksum.
# Used by GitHub Codespaces. On your own computer, install kind yourself.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/versions.env

if command -v kind >/dev/null; then
  echo "kind is already installed."
  exit 0
fi
curl -fsSL -o /tmp/kind "https://github.com/kubernetes-sigs/kind/releases/download/$KIND_VERSION/kind-linux-amd64"
echo "$KIND_SHA256  /tmp/kind" | sha256sum -c -
sudo install -m 0755 /tmp/kind /usr/local/bin/kind
rm /tmp/kind
echo
echo "Ready. Type: make up"

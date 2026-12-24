#!/usr/bin/env bash
# Shared helpers.

# Prints a pod that meets the "restricted" Pod Security Standard, so the only
# thing that can refuse it is the control being tested.
#   restricted_pod NAME NAMESPACE IMAGE [LABEL_APP] [COMMAND...]
restricted_pod() {
  local name=$1 ns=$2 image=$3 app=${4:-$1}
  shift 4 2>/dev/null || shift $#
  local cmd=""
  if (($#)); then
    cmd="      command: [$(printf '"%s", ' "$@" | sed 's/, $//')]"
  fi
  cat <<YAML
apiVersion: v1
kind: Pod
metadata:
  name: $name
  namespace: $ns
  labels:
    app: $app
spec:
  automountServiceAccountToken: false
  securityContext:
    runAsNonRoot: true
    runAsUser: 101
    seccompProfile:
      type: RuntimeDefault
  containers:
    - name: main
      image: $image
$cmd
      securityContext:
        allowPrivilegeEscalation: false
        capabilities:
          drop: ["ALL"]
YAML
}

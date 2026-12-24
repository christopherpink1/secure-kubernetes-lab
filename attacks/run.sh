#!/usr/bin/env bash
# shellcheck disable=SC2329  # helpers below are called through result()
# Attacks the lab and checks that every attempt is stopped.
# It first proves the app works, so a "blocked" result can't come from a broken app.
#   attacks/run.sh                  print results
#   attacks/run.sh --summary FILE   also write a Markdown table to FILE
#   REQUIRE_FALCO=1                 fail if runtime detection isn't installed
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
source scripts/versions.env
source scripts/lib.sh

SUMMARY=""
[[ "${1:-}" == "--summary" ]] && SUMMARY=${2:?file name needed}

ROWS=()
FAILED=0

if ! kubectl get namespace web >/dev/null 2>&1; then
  echo "No lab cluster found. Run 'make up' first (about five minutes), then 'make attack'." >&2
  exit 1
fi
record() { # name, control (empty for app checks), expected, PASS|FAIL|SKIP, detail
  ROWS+=("$1|$2|$3|$4")
  [[ $4 == FAIL ]] && FAILED=1
  printf '%-5s %-44s %s\n' "$4" "$1" "$5"
}
result() { if "$@"; then echo PASS; else echo FAIL; fi; }

# True if the API server refuses the manifest on stdin with a message matching $1.
refused_with() {
  local out
  out=$(kubectl apply --dry-run=server -f - 2>&1)
  grep -Eiq "$1" <<<"$out"
}
contains() { [[ $1 == *"$2"* ]]; }
db_replied() { [[ $1 == *PONG* || $1 == *NOAUTH* ]]; }
no_db_reply() { ! db_replied "$1"; }
falco_alerted() {
  local logs
  logs=$(kubectl -n falco logs -l app.kubernetes.io/name=falco -c falco --tail=-1 --max-log-requests=10 2>/dev/null)
  grep -q "Shell started in lab container" <<<"$logs"
}

echo "== Checking the app works"
out=$(kubectl -n web exec deploy/web -- wget -q -O - http://127.0.0.1:8080/ 2>&1)
record "Web app serves its page" "" "Works" "$(result contains "$out" "Secure Kubernetes Lab")" "HTTP request inside the pod"

out=$(kubectl -n web exec deploy/web -- timeout 8 redis-cli -h db.db.svc.cluster.local ping 2>&1)
record "Web app reaches the database" "" "Works" "$(result db_replied "$out")" "${out//$'\n'/ }"

out=$(kubectl auth can-i get configmap/web-config -n web --as=system:serviceaccount:web:web-app 2>&1)
record "Web app reads its own settings" "" "Works" "$(result contains "$out" "yes")" "can-i: $out"

if ((FAILED)); then
  echo
  echo "The app isn't working, so attack results would mean nothing. Check 'kubectl get pods -A', or run 'make up' again." >&2
  exit 1
fi

echo
echo "== Attacking"

# 1. A privileged container could take over the node.
r=$(result refused_with "violates PodSecurity" <<YAML
apiVersion: v1
kind: Pod
metadata: { name: attack-privileged, namespace: web }
spec:
  containers:
    - name: main
      image: $IMAGE_PREFIX/web:main
      securityContext: { privileged: true }
YAML
)
record "Run a privileged container" "Pod Security Standards" "Refused" "$r" "admission refused"

# 2. An image from an unknown registry.
r=$(restricted_pod attack-untrusted web docker.io/library/busybox:1.37 | result refused_with "restrict-image-registries")
record "Deploy an image from an untrusted registry" "Kyverno registry allowlist" "Refused" "$r" "admission refused"

# 3. Our own registry, but never signed by the pipeline.
r=$(restricted_pod attack-unsigned web "$IMAGE_PREFIX/unsigned:main" | result refused_with "verify-image-signatures|signature")
record "Deploy an unsigned image" "Kyverno signature check" "Refused" "$r" "admission refused"

# 4. A pod that isn't the web app tries to reach the database.
kubectl -n web delete pod intruder --ignore-not-found --wait >/dev/null 2>&1
restricted_pod intruder web "$IMAGE_PREFIX/web:main" intruder sleep 600 | kubectl apply -f - >/dev/null
kubectl -n web wait --for=condition=Ready pod/intruder --timeout=180s >/dev/null
out=$(kubectl -n web exec intruder -- timeout 8 redis-cli -h db.db.svc.cluster.local ping 2>&1)
record "Reach the database from an unapproved pod" "Network policy" "Blocked" "$(result no_db_reply "$out")" "no reply"
kubectl -n web delete pod intruder --wait=false >/dev/null 2>&1

# 5. The web app tries to send data to the internet.
if kubectl -n web exec deploy/web -- timeout 10 wget -q -T 6 -O /dev/null http://example.com >/dev/null 2>&1; then r=FAIL; else r=PASS; fi
record "Send data out to the internet" "Network policy" "Blocked" "$r" "no connection"

# 6. The web app's identity tries to read the database password.
out=$(kubectl auth can-i get secret/db-credentials -n db --as=system:serviceaccount:web:web-app 2>&1)
record "Read the database password" "RBAC" "Denied" "$(result contains "$out" "no")" "can-i: $out"

# 7. Someone opens a shell inside a running container.
if kubectl get namespace falco >/dev/null 2>&1; then
  kubectl -n web exec deploy/web -- sh -c 'id' >/dev/null 2>&1
  r=FAIL
  for _ in $(seq 1 24); do
    if falco_alerted; then r=PASS; break; fi
    sleep 5
  done
  record "Open a shell inside a container" "Falco runtime detection" "Alert raised" "$r" "alert in Falco logs"
else
  status=SKIP
  [[ "${REQUIRE_FALCO:-0}" == 1 ]] && status=FAIL
  record "Open a shell inside a container" "Falco runtime detection" "Alert raised" "$status" "Falco not installed"
fi

# Results
attacks=0; stopped=0; skipped=0
for row in "${ROWS[@]}"; do
  IFS='|' read -r _ control _ status <<<"$row"
  [[ -z $control ]] && continue
  if [[ $status == SKIP ]]; then skipped=$((skipped + 1)); continue; fi
  attacks=$((attacks + 1))
  [[ $status == PASS ]] && stopped=$((stopped + 1))
done
echo
echo "$stopped of $attacks attacks stopped."
((skipped)) && echo "$skipped skipped (runtime detection isn't installed here)."

if [[ -n $SUMMARY ]]; then
  {
    echo "### $stopped of $attacks attacks stopped"
    echo
    echo "| Check | What stopped it | Expected | Result |"
    echo "|---|---|---|---|"
    for row in "${ROWS[@]}"; do
      IFS='|' read -r name control expected status <<<"$row"
      case $status in PASS) icon="✅" ;; FAIL) icon="❌" ;; *) icon="⏭️" ;; esac
      echo "| $name | ${control:-App check} | $expected | $icon $status |"
    done
  } >>"$SUMMARY"
fi

exit $FAILED

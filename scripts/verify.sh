#!/usr/bin/env bash
source "$(dirname "$0")/common.sh"
assert_namespace
require curl python3
evidence verify
exec > >(tee "$EVIDENCE/checks.txt") 2>&1

operator=system:serviceaccount:finance:finance-operator
can() {
    local expected=$1
    shift
    local actual
    actual=$(kn auth can-i --as "$operator" "$@" || true)
    [[ $actual == "$expected" ]] || die "RBAC $*: expected $expected, got $actual"
    printf 'PASS RBAC %s = %s\n' "$*" "$actual"
}
can yes list pods
can yes get pods --subresource=log
can yes list deployments.apps
can yes list services
can no delete pods
can no delete deployments.apps
can no get secrets
can no list pods -n kube-system

probe=$(apply_image k8s/probe-pod.yaml create -o name)
trap 'kn delete "$probe" --ignore-not-found --wait=false' EXIT
kn wait --for=condition=Ready "$probe" --timeout=90s

# Test on the real Pod identities. Use the same DB Pod IP for positive and
# negative controls so that DNS failure cannot masquerade as isolation.
database_ip=$(kn get pod postgres-0 -o 'jsonpath={.status.podIP}')
[[ -n $database_ip ]]
kn exec deploy/backend -- python -c '
import socket, sys
for service in ("backend.finance.svc.cluster.local", "postgres.finance.svc.cluster.local"):
    print("DNS", service, socket.gethostbyname(service))
with socket.create_connection((sys.argv[1], 5432), 3):
    print("PASS backend → PostgreSQL Pod 5432")
' "$database_ip"
kn exec deploy/frontend -- wget -qO- -T 5 http://backend:8000/health/ready
printf '\nPASS frontend → backend ClusterIP and DB readiness\n'

kn exec deploy/frontend -- sh -ec '
    command -v nc >/dev/null
    http=$(printf "GET /health/live HTTP/1.0\r\n\r\n" | nc -w 3 backend 8000)
    case "$http" in
      HTTP/1.1\ 200*) ;;
      *) echo "FAIL nc positive control to Backend"; exit 1 ;;
    esac
    # Send the PostgreSQL SSLRequest without authentication. A reachable
    # PostgreSQL server replies with one byte (S or N).
    reply=$(printf "\000\000\000\010\004\322\026\057" | nc -w 3 "$1" 5432 2>&1 || true)
    case "$reply" in
      *timed\ out*) echo "PASS frontend → PostgreSQL Pod blocked";;
      S|N) echo "FAIL frontend → PostgreSQL Pod accepted"; exit 1;;
      *) printf "Unexpected TCP test result: %s\n" "$reply"; exit 1;;
    esac
' sh "$database_ip"
kn exec "$probe" -- python -c '
import socket, sys
print("DNS from other Pod:", socket.gethostbyname("postgres.finance.svc.cluster.local"))
for host, port in ((sys.argv[1], 5432), ("backend.finance.svc.cluster.local", 8000)):
    try:
        with socket.create_connection((host, port), 3):
            raise SystemExit(f"FAIL other Pod → {host}:{port} accepted")
    except TimeoutError:
        print(f"PASS other Pod → {host}:{port} blocked")
' "$database_ip"
kn exec deploy/backend -- python -c 'from urllib.request import urlopen; print(urlopen("http://127.0.0.1:8000/metrics").status)'
python3 scripts/smoke.py --replicas "${EXPECT_REPLICAS:-1}"
kc get nodes -o wide > "$EVIDENCE/nodes.txt"
kn get pod,deploy,sts,svc,endpointslice,pvc -o wide > "$EVIDENCE/resources.txt"

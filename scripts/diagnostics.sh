#!/usr/bin/env bash
source "$(dirname "$0")/common.sh"
assert_namespace
require python3
evidence diagnostics
kc get nodes -o wide > "$EVIDENCE/nodes.txt"
kn get pod,deploy,sts,svc,endpointslice,pvc,job,pdb,hpa -o wide > "$EVIDENCE/resources.txt"
kn get networkpolicy,resourcequota,limitrange,role,rolebinding > "$EVIDENCE/policies.txt"
kn get events --sort-by=.metadata.creationTimestamp > "$EVIDENCE/events.txt"
kc -n calico-system get pod -o wide > "$EVIDENCE/calico.txt"
if ! kn top pods > "$EVIDENCE/pod-usage.txt"; then
    printf 'Metrics API unavailable for Pods.\n' >&2
fi
if ! kc top nodes > "$EVIDENCE/node-usage.txt"; then
    printf 'Metrics API unavailable for Nodes.\n' >&2
fi
backend_pod=$(ready_pod backend)
kn exec "$backend_pod" -- python -c '
from urllib.request import urlopen
print(urlopen("http://127.0.0.1:8000/metrics", timeout=5).read().decode(), end="")
' > "$EVIDENCE/http.prom"

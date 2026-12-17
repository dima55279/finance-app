#!/usr/bin/env bash
source "$(dirname "$0")/common.sh"
assert_namespace
require python3 openssl
evidence hpa
exec > >(tee "$EVIDENCE/hpa.txt") 2>&1
kn get hpa backend
kn top pod -l app=backend
baseline=$(kn get deployment backend -o jsonpath='{.status.availableReplicas}')
[[ $baseline == 1 ]] || die 'Wait for HPA to return to one available Backend replica.'
email="course-load-$(openssl rand -hex 8)@example.com"
FINANCE_LOAD_EMAIL=$email python3 - <<'PY'
import os
import json
import secrets
from urllib.request import Request, urlopen
body = json.dumps({
    "email": os.environ["FINANCE_LOAD_EMAIL"], "name": "Course", "surname": "Load",
    "password": secrets.token_hex(18),
}).encode()
with urlopen(Request("http://127.0.0.1:8080/api/user/register", body, {"Content-Type": "application/json"}), timeout=20) as response:
    if response.status != 201:
        raise SystemExit("Cannot create the synthetic load user")
PY
kn create configmap finance-load --from-file=load.py=scripts/load.py --from-literal=LOAD_EMAIL="$email" \
    --dry-run=client -o yaml | kn apply -f -
job=$(apply_image k8s/load-job.yaml create -o name)
scaled=false
for ((i=0; i<58; i++)); do
    date -u +%FT%TZ
    kn get hpa backend
    kn get pods -l app=backend -o wide
    available=$(kn get deployment backend -o jsonpath='{.status.availableReplicas}')
    if (( ${available:-0} > baseline )); then scaled=true; fi
    conditions=$(kn get "$job" -o 'jsonpath={range .status.conditions[*]}{.type}={.status}{"\n"}{end}')
    if [[ $conditions == *Complete=True* || $conditions == *Failed=True* ]]; then break; fi
    sleep 5
done
wait_job "$job" 70
kn logs "$job"
kn describe hpa backend
[[ $scaled == true ]] || die 'FAIL HPA did not increase available replicas during load'
printf 'PASS HPA increased available replicas from 1\n'

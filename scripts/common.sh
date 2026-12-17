#!/usr/bin/env bash
set -Eeuo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT"
CLUSTER=finance-course
CONTEXT=kind-finance-course
NAMESPACE=finance
KUBE_FILE="$ROOT/.kube/config"
NODE_IMAGE=kindest/node:v1.36.4@sha256:099e049362a1526b2db71494e1947aae99bd16290d7c895f2b7ea312e3cbfaed
CALICO_VERSION=v3.33.1
METRICS_VERSION=v0.9.1
MONITORING_CHART=96.5.0
MONITORING_NS=finance-monitoring
IMAGE_TAG=${IMAGE_TAG:-course-v1}

die() { printf '%s\n' "$*" >&2; exit 1; }

require() {
    local tool
    for tool; do
        command -v "$tool" >/dev/null || die "Missing required command: $tool"
    done
}

valid_tag() {
    [[ $1 =~ ^[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,127}$ ]] || die "Invalid image tag"
}

kc() { kubectl --kubeconfig "$KUBE_FILE" --context "$CONTEXT" "$@"; }
kn() { kc --namespace "$NAMESPACE" "$@"; }
hc() { helm --kubeconfig "$KUBE_FILE" --kube-context "$CONTEXT" "$@"; }

assert_cluster() {
    require docker kind kubectl
    [[ -s $KUBE_FILE ]] || die "Missing isolated kubeconfig: $KUBE_FILE"
    [[ $(kubectl --kubeconfig "$KUBE_FILE" config current-context) == "$CONTEXT" ]] ||
        die "Current context in the course kubeconfig is not $CONTEXT"
    kind get clusters | grep -Fx "$CLUSTER" >/dev/null || die "kind cluster $CLUSTER does not exist"
    local live_config live_identity saved_identity fields
    live_config=$(kind get kubeconfig --name "$CLUSTER")
    fields='{.clusters[0].cluster.server}{" "}{.clusters[0].cluster.certificate-authority-data}'
    live_identity=$(kubectl --kubeconfig /dev/stdin config view --raw --minify -o "jsonpath=$fields" <<<"$live_config")
    saved_identity=$(kc config view --raw --minify -o "jsonpath=$fields")
    [[ -n $live_identity && $saved_identity == "$live_identity" ]] ||
        die "Kubeconfig endpoint or CA differs from the local kind cluster"
}

assert_namespace() {
    assert_cluster
    [[ $(kc get namespace "$NAMESPACE" -o jsonpath='{.metadata.labels.pod-security\.kubernetes\.io/enforce}') == restricted ]] ||
        die "Missing course namespace or namespace security label"
}

evidence() {
    umask 077
    EVIDENCE=$(mktemp -d "$ROOT/artifacts/kubernetes-course/$(date -u +%Y%m%dT%H%M%SZ)-$1.XXXXXX")
    printf 'Evidence: %s\n' "$EVIDENCE"
}

ready_pod() {
    kn get pods -l "app=$1" -o json | python3 -c '
import json, sys

for pod in json.load(sys.stdin)["items"]:
    metadata = pod["metadata"]
    if not metadata.get("deletionTimestamp") and any(
        c["type"] == "Ready" and c["status"] == "True"
        for c in pod["status"].get("conditions", [])
    ):
        print(metadata["name"])
        break
else:
    raise SystemExit("No Ready Pod for " + sys.argv[1])
' "$1"
}

apply_image() {
    local file=$1
    shift
    valid_tag "$IMAGE_TAG"
    sed "s/:course-v1\$/:$IMAGE_TAG/" "$file" | kn "$@" -f -
}

wait_job() {
    local job=$1 seconds=${2:-270} conditions
    local until=$((SECONDS + seconds))
    while (( SECONDS < until )); do
        conditions=$(kn get "$job" -o 'jsonpath={range .status.conditions[*]}{.type}={.status}{"\n"}{end}')
        if [[ $conditions == *Complete=True* ]]; then
            return
        fi
        if [[ $conditions == *Failed=True* ]]; then
            break
        fi
        sleep 3
    done
    kn describe "$job" >&2
    kn logs "$job" >&2 || true
    return 1
}

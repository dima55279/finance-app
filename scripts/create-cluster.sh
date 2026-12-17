#!/usr/bin/env bash
source "$(dirname "$0")/common.sh"
scripts/check-environment.sh
if kind get clusters | grep -Fx "$CLUSTER" >/dev/null; then
    assert_cluster
else
    docker_cidr=${FINANCE_DOCKER_CIDR:-10.230.254.0/24}
    python3 scripts/check-subnets.py --docker-cidr "$docker_cidr" --additional-cidrs "$@"
    if ! docker network inspect kind >/dev/null 2>&1; then
        docker network create --driver bridge --subnet "$docker_cidr" kind
    fi
    mkdir -p .kube
    umask 077
    kind create cluster --name "$CLUSTER" --config k8s/kind.yaml --image "$NODE_IMAGE" --kubeconfig "$KUBE_FILE"
fi
scripts/install-cni.sh

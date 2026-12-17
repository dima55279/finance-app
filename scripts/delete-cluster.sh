#!/usr/bin/env bash
source "$(dirname "$0")/common.sh"
[[ ${1:-} == --confirm=finance-course ]] ||
    die "Cluster and its local PostgreSQL volume will be removed. Use --confirm=finance-course to proceed."
assert_cluster
kind delete cluster --name "$CLUSTER" --kubeconfig "$KUBE_FILE"

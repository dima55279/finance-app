#!/usr/bin/env bash
source "$(dirname "$0")/common.sh"
assert_cluster
valid_tag "$IMAGE_TAG"
kind load docker-image --name "$CLUSTER" "finance-backend:$IMAGE_TAG" "finance-frontend:$IMAGE_TAG"

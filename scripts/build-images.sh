#!/usr/bin/env bash
source "$(dirname "$0")/common.sh"
require docker
valid_tag "$IMAGE_TAG"
docker build --file docker/backend.Dockerfile --tag "finance-backend:$IMAGE_TAG" --build-arg "FINANCE_BUILD_VERSION=$IMAGE_TAG" .
docker build --file docker/frontend.Dockerfile --tag "finance-frontend:$IMAGE_TAG" .

#!/usr/bin/env bash
source "$(dirname "$0")/common.sh"
require docker kind kubectl helm python3 curl openssl ip
docker info --format 'Docker {{.ServerVersion}} / {{.OSType}} / cgroup {{.CgroupVersion}} / CPU {{.NCPU}} / RAM {{.MemTotal}} bytes'
docker compose version
kind version
kubectl version --client
helm version --short
python3 --version
[[ $(docker info --format '{{.OSType}} {{.CgroupVersion}}') == 'linux 2' ]] ||
    die 'Use a Linux Docker daemon with cgroup v2.'

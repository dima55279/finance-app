#!/usr/bin/env bash
source "$(dirname "$0")/common.sh"
scenario=${1:-}
[[ $scenario =~ ^(manual|replace|drain|rollout|persistence)$ ]] || die 'Use manual, replace, drain, rollout or persistence.'
[[ ${2:-} == --confirm=finance-course ]] || die 'Run only on synthetic data with --confirm=finance-course.'
assert_namespace
require python3 curl
evidence "$scenario"
exec > >(tee "$EVIDENCE/result.txt") 2>&1

show() { kn get deployment,pods,replicaset,pvc -o wide; }
ready() { curl -fsS --max-time 5 http://127.0.0.1:8080/api/health/ready >/dev/null; }
roll() { kn rollout status deployment/backend --timeout=420s; }
pod_uid() { kn get pod "$1" -o jsonpath='{.metadata.uid}'; }
pod_version() {
    curl -fsS --max-time 5 -D - -o /dev/null http://127.0.0.1:8080/api/health/ready |
        awk 'tolower($1)=="x-finance-version:" {gsub("\r","",$2); print $2}'
}

case $scenario in
    manual)
        [[ -z $(kn get hpa/backend --ignore-not-found -o name) ]] ||
            die 'Run before installing HPA, or suspend HPA as documented.'
        kn scale deployment/backend --replicas=1
        roll
        show
        kn scale deployment/backend --replicas=3
        roll
        show
        [[ $(kn get deployment backend -o jsonpath='{.status.availableReplicas}') == 3 ]]
        nodes=$(kn get pod -l app=backend -o 'jsonpath={range .items[*]}{.spec.nodeName}{"\n"}{end}' | sort -u)
        [[ $(wc -l <<<"$nodes") == 2 ]] || die "Expected Backend on both workers, got $nodes"
        python3 scripts/smoke.py --replicas 3
        ;;
    replace)
        pod=$(kn get pod -l app=backend -o jsonpath='{.items[0].metadata.name}')
        old=$(pod_uid "$pod")
        kn get pod "$pod" -o wide
        kn delete pod "$pod" --timeout=75s
        roll
        ready
        kn get pods -l app=backend -o wide
        [[ -z $(kn get pod "$pod" --ignore-not-found -o name) ]] || die "Old Pod still exists: $old"
        ;;
    drain)
        [[ $(kn get deployment backend -o jsonpath='{.status.availableReplicas}') -ge 2 ]] ||
            die 'Run manual first so the Backend PDB permits evictions.'
        [[ $(kn get deployment frontend -o jsonpath='{.status.availableReplicas}') -ge 2 ]] ||
            die 'At least two available Frontend replicas are required.'
        db_node=$(kn get pod postgres-0 -o jsonpath='{.spec.nodeName}')
        case $db_node in
            "$CLUSTER-worker") node="$CLUSTER-worker2" ;;
            "$CLUSTER-worker2") node="$CLUSTER-worker" ;;
            *) die 'Cannot identify the worker holding the PostgreSQL volume.' ;;
        esac
        [[ $(kc get node "$node" -o jsonpath='{.spec.unschedulable}') != true ]] || die "Node already cordoned."
        trap 'kc uncordon "$node"' EXIT
        selector='finance-course/stateless=true'
        locations=$(kc get pods -A -l "$selector" --field-selector="spec.nodeName=$node" -o 'jsonpath={range .items[*]}{.metadata.namespace}{"\n"}{end}')
        if [[ -n $locations && $(sort -u <<<"$locations") != "$NAMESPACE" ]]; then
            die "Drain selector matched a Pod outside $NAMESPACE."
        fi
        kc cordon "$node"
        kc get node "$node" -o wide
        kc drain "$node" --pod-selector="$selector" --ignore-daemonsets --timeout=420s
        roll
        kn rollout status deployment/frontend --timeout=420s
        ready
        [[ -z $(kn get pods -l 'app in (frontend,backend)' --field-selector="spec.nodeName=$node" -o name) ]]
        show
        kc uncordon "$node"
        trap - EXIT
        [[ $(kc get node "$node" -o jsonpath='{.spec.unschedulable}') != true ]]
        kc get node "$node" -o wide
        ;;
    rollout)
        new_tag=${3:-course-v2}
        valid_tag "$new_tag"
        old_image=$(kn get deployment backend -o jsonpath='{.spec.template.spec.containers[0].image}')
        old_version=$(pod_version)
        new_image="finance-backend:$new_tag"
        [[ $new_image != "$old_image" && -n $old_version ]] || die 'Use a new loaded tag.'
        docker image inspect "$new_image" >/dev/null
        verify_rollout() {
            local command_status=0
            kn rollout status deployment/backend --timeout=420s &
            local watcher=$!
            while kill -0 "$watcher" 2>/dev/null; do
                if ! ready; then command_status=1; fi
                sleep 1
            done
            wait "$watcher" || return "$?"
            [[ $command_status == 0 ]]
        }
        kn set image deployment/backend "backend=$new_image"
        trap 'kn rollout undo deployment/backend && roll' EXIT
        verify_rollout
        new_version=$(pod_version)
        [[ $new_version == "$new_tag" ]]
        printf 'Backend version after update: %s\n' "$new_version"
        kn rollout history deployment/backend
        show
        kn rollout undo deployment/backend
        trap - EXIT
        verify_rollout
        [[ $(kn get deployment backend -o jsonpath='{.spec.template.spec.containers[0].image}') == "$old_image" ]]
        restored_version=$(pod_version)
        [[ $restored_version == "$old_version" ]]
        printf 'Backend version after rollback: %s\n' "$restored_version"
        ;;
    persistence)
        scripts/db.sh count | tee "$EVIDENCE/before.txt"
        awk -F= '/^synthetic_operations=/ {found=1; if ($2<1) exit 1} END {if (!found) exit 1}' "$EVIDENCE/before.txt"
        old=$(pod_uid postgres-0)
        claim=$(kn get pvc data-postgres-0 -o jsonpath='{.metadata.uid}')
        kn delete pod postgres-0 --timeout=120s
        kn rollout status statefulset/postgres --timeout=260s
        kn wait --for=condition=Ready pod/postgres-0 --timeout=260s
        new_uid=$(pod_uid postgres-0)
        [[ $new_uid != "$old" ]]
        [[ $(kn get pvc data-postgres-0 -o jsonpath='{.metadata.uid}') == "$claim" ]]
        printf 'PostgreSQL Pod UID before: %s\nPostgreSQL Pod UID after: %s\nPVC UID: %s\n' "$old" "$new_uid" "$claim"
        scripts/db.sh count | tee "$EVIDENCE/after.txt"
        diff -u "$EVIDENCE/before.txt" "$EVIDENCE/after.txt"
        curl -fsS --max-time 5 --retry 8 --retry-delay 2 http://127.0.0.1:8080/api/health/ready
        printf '\n'
        ;;
esac
kn get events --sort-by=.metadata.creationTimestamp > "$EVIDENCE/events.txt"
printf 'PASS %s\n' "$scenario"

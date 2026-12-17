#!/usr/bin/env bash
source "$(dirname "$0")/common.sh"
assert_cluster
require python3
valid_tag "$IMAGE_TAG"
frontend=${FRONTEND_REPLICAS:-2}
backend=${BACKEND_REPLICAS:-1}
[[ $frontend =~ ^[1-5]$ && $backend =~ ^[1-5]$ ]] || die 'Replica counts must be between 1 and 5.'

docker_cidr=$(docker network inspect kind | python3 -c '
import ipaddress, json, sys
items = json.load(sys.stdin)[0]["IPAM"]["Config"]
print(next(str(ipaddress.IPv4Network(item["Subnet"])) for item in items if ":" not in item.get("Subnet", ":")))
')
# With VXLAN, kube-proxy can SNAT a remote NodePort endpoint to the
# publishing node's tunnel address. Allow that one source, outside Pod IPAM.
frontend_vtep=$(kc get node "$CLUSTER-control-plane" \
    -o 'jsonpath={.metadata.annotations.projectcalico\.org/IPv4VXLANTunnelAddr}')
[[ $frontend_vtep =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] ||
    die 'Calico has not assigned an IPv4 VXLAN tunnel address to the control plane.'
kc apply -f k8s/00-namespace.yaml
kn apply -f k8s/01-config.yaml -f k8s/02-rbac.yaml -f k8s/03-resources.yaml \
    -f k8s/05-services.yaml -f k8s/06-postgres.yaml -f k8s/08-pdb.yaml
awk -v bridge="$docker_cidr" -v vtep="$frontend_vtep" '
    /cidr: 10[.]230[.]254[.]0\/24/ {
        sub(/10[.]230[.]254[.]0\/24/, bridge)
        print
        print "        - ipBlock: {cidr: " vtep "/32}"
        next
    }
    {print}
' k8s/04-network.yaml | kn apply -f -

# Create once. The existing PostgreSQL volume and all replicas keep the same keys.
if [[ -z $(kn get secret finance-secrets --ignore-not-found -o name) ]]; then
    python3 scripts/render-secret.py | kn create -f -
fi
kn rollout status statefulset/postgres --timeout=300s
job=$(apply_image k8s/migration-job.yaml create -o name)
wait_job "$job"
kn logs "$job"

for component in frontend backend; do
    existing=$(kn get "deployment/$component" --ignore-not-found -o name)
    apply_image "k8s/07-$component.yaml" apply
    if [[ -z $existing ]]; then
        if [[ $component == frontend ]]; then
            kn scale "deployment/$component" --replicas="$frontend"
        else
            kn scale "deployment/$component" --replicas="$backend"
        fi
    fi
    kn rollout status "deployment/$component" --timeout=270s
done
kn get pods,svc,pvc -o wide

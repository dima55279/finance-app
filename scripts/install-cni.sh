#!/usr/bin/env bash
source "$(dirname "$0")/common.sh"
assert_cluster
require helm
hc repo add projectcalico https://docs.tigera.io/calico/charts --force-update
hc template calico-crds projectcalico/projectcalico.org.v3 --version "$CALICO_VERSION" \
    --api-versions admissionregistration.k8s.io/v1/MutatingAdmissionPolicy |
    kc apply --server-side -f -
pod_cidr=$(sed -nE 's/^  podSubnet: "([^"]+)"$/\1/p' k8s/kind.yaml)
hc upgrade --install calico projectcalico/tigera-operator --namespace tigera-operator \
    --create-namespace --version "$CALICO_VERSION" -f k8s/calico-values.yaml \
    --set-string "installation.calicoNetwork.ipPools[0].cidr=$pod_cidr" \
    --set-string "installation.calicoNetwork.ipPools[0].encapsulation=VXLAN,installation.calicoNetwork.ipPools[0].natOutgoing=Enabled,installation.calicoNetwork.ipPools[0].nodeSelector=all()" \
    --wait --timeout 7m
kc -n calico-system wait --for=create daemonset/calico-node --timeout=420s
kc -n calico-system rollout status daemonset/calico-node --timeout=420s
kc wait --for=condition=Ready node --all --timeout=300s
kc -n kube-system rollout status deployment/coredns --timeout=180s
kc label node "$CLUSTER-worker" "$CLUSTER-worker2" finance-course/worker=true node-role.kubernetes.io/worker= --overwrite
kc get nodes -o wide

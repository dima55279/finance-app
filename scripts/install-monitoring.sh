#!/usr/bin/env bash
source "$(dirname "$0")/common.sh"
mode=${1:-light}
[[ $mode == light || $mode == full ]] || die 'Use light or full.'
assert_namespace
kc apply -f "https://github.com/kubernetes-sigs/metrics-server/releases/download/$METRICS_VERSION/components.yaml"
if [[ $(kc -n kube-system get deployment metrics-server -o jsonpath='{.spec.template.spec.containers[0].args}') != *--kubelet-insecure-tls* ]]; then
    kc -n kube-system patch deployment metrics-server --type=json --patch-file k8s/monitoring/metrics-server-patch.json
fi
kc -n kube-system rollout status deployment/metrics-server --timeout=240s
kc wait --for=condition=Available apiservice/v1beta1.metrics.k8s.io --timeout=180s
kn apply -f k8s/hpa.yaml
if [[ $mode == full ]]; then
    require helm
    hc upgrade --install finance-observe oci://ghcr.io/prometheus-community/charts/kube-prometheus-stack \
        --version "$MONITORING_CHART" --namespace "$MONITORING_NS" --create-namespace \
        -f k8s/monitoring/values.yaml --wait --timeout 12m
    kc apply -f k8s/monitoring/backend-monitor.yaml
    kc -n "$MONITORING_NS" create configmap finance-dashboard \
        --from-file=finance.json=k8s/monitoring/finance-dashboard.json --dry-run=client -o yaml |
        kc label --local -f - grafana_dashboard=1 -o yaml | kc apply -f -
fi
kn get hpa

# Версии компонентов

| Компонент | Версия стенда |
|---|---|
| kind | 0.33.0 |
| Kubernetes и kubectl | 1.36.4, образ kindest/node закреплён по digest в `scripts/common.sh` |
| Calico и Tigera Operator | 3.33.1, dataplane iptables и VXLAN |
| Helm | 3.22.2 |
| Metrics Server | 0.9.1 |
| kube-prometheus-stack | 96.5.0 |
| Prometheus Operator / Prometheus | 0.95.2 / 3.17.0-distroless |
| Grafana / Helm chart Grafana | 13.4.0-distroless / 15.2.0 |
| PostgreSQL | 17.12 Alpine 3.25 |
| Python / Poetry | 3.14.11 slim Bookworm / 2.2.1 |
| FastAPI / Uvicorn / SQLAlchemy / asyncpg / Alembic | 0.127.0 / 0.40.0 / 2.0.45 / 0.31.0 / 1.17.2 |
| Node.js / Nginx | 24.24.0 LTS Build / 1.30.9 Alpine Unprivileged (GHCR) |
| React / Redux Toolkit / Chart.js | 19.2.3 / 2.11.2 / 4.5.1 |
| Docker и Compose | CLI 29.8.1 и плагин 5.5.1 доступны в окружении проверки; для стенда требуется Linux Engine с cgroup v2 |

Используются `npm ci` и `poetry sync --no-root` по lock-файлам. Тег каждого базового образа содержит версию. Образ Kubernetes закреплён дополнительно по digest. Образы приложения собираются локально и загружаются в каждый узел kind. Для повторного развёртывания обновления используйте новый `IMAGE_TAG`.

Calico 3.33 тестируется на Kubernetes 1.35–1.37. Metrics Server 0.9.x поддерживает Kubernetes 1.34+. Chart kube-prometheus-stack 96.5.0 требует Kubernetes версии 1.25 или новее. Используйте kubectl той же minor-версии, что и сервер. [kind](https://github.com/kubernetes-sigs/kind/releases/tag/v0.33.0), [Calico](https://docs.tigera.io/calico/latest/getting-started/kubernetes/requirements), [Helm](https://github.com/helm/helm/releases/tag/v3.22.2), [Metrics Server](https://github.com/kubernetes-sigs/metrics-server/tree/v0.9.1), [kube-prometheus-stack](https://github.com/prometheus-community/helm-charts/blob/kube-prometheus-stack-96.5.0/charts/kube-prometheus-stack/Chart.yaml).

Установка бинарных файлов и проверка контрольных сумм описаны в официальных инструкциях. [Docker](https://docs.docker.com/engine/install/), [Docker Desktop WSL2](https://docs.docker.com/desktop/features/wsl/), [kubectl](https://kubernetes.io/docs/tasks/tools/install-kubectl-linux/), [kind](https://kind.sigs.k8s.io/docs/user/quick-start/), [Helm](https://helm.sh/docs/intro/install/).

Проверки в рабочей среде выполнялись с Node.js 24.21.0, npm 12.2.0, Python 3.14.4 и PostgreSQL 14.25. Они перечислены вместе с пределами проверки в [TEST_RESULTS.md](TEST_RESULTS.md).

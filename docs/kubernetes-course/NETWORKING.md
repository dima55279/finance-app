# Сетевая топология

```mermaid
flowchart TB
  Local["Браузер · loopback:8080"] --> CP["Control Plane · NodePort 30080"]
  subgraph Bridge["Docker bridge kind · 10.230.254.0/24"]
    CP
    W1["Worker 1"]
    W2["Worker 2"]
    W1 <-->|"Calico VXLAN / UDP 4789"| W2
  end
  CP --> S["Service frontend · NodePort и ClusterIP"]
  S --> F["Frontend Pod"]
  F --> B["Service backend · ClusterIP:8000"]
  B --> A["Backend Pods"]
  A --> DB["Service postgres · ClusterIP:5432"]
  DB --> PG["postgres-0"]
  A -.-> DNS["CoreDNS UDP/TCP 53"]
  F -.-> DNS
```

| Сеть | Значение по умолчанию | Назначение |
|---|---|---|
| Docker bridge `kind` | `10.230.254.0/24` | IP контейнеров-узлов |
| Pod CIDR | `10.231.0.0/16` | IP Pod, Calico IPAM |
| Service CIDR | `10.232.0.0/16` | Виртуальные IP сервисов |
| Порты хоста | `127.0.0.1:8080`, динамический loopback-порт Kubernetes API | Локальный доступ |

Проверьте `ip -4 route`, `docker network ls` и активные маршруты VPN. Скрипт проверяет маршруты Linux/WSL и адреса Docker. В Windows дополнительно выполните `Get-NetRoute -AddressFamily IPv4 | Sort-Object DestinationPrefix` в PowerShell. Если часть маршрутов Windows отсутствует в WSL, передайте соответствующие ненулевые CIDR параметрами `create-cluster.sh`, например `./scripts/create-cluster.sh 192.168.10.0/24 10.250.0.0/16`.

При пересечении измените `podSubnet`/`serviceSubnet` в `k8s/kind.yaml` **до создания кластера**. Скрипт подставляет Pod CIDR в настройки Calico. Для Docker используйте `FINANCE_DOCKER_CIDR=172.29.254.0/24 ./scripts/create-cluster.sh`, если этот диапазон свободен. При наличии чужого kind-кластера согласуйте диапазон с существующей сетью `kind`; скрипт её не удаляет. При развёртывании политика Frontend получает CIDR фактического Docker bridge и адрес VXLAN-интерфейса Control Plane как один адрес `/32`. При маршрутизации NodePort на другой узел в режиме `Cluster` kube-proxy может использовать этот адрес для SNAT. Calico резервирует адрес интерфейса и не назначает его Pod.

CoreDNS разрешает имена `backend.finance.svc.cluster.local` и `postgres.finance.svc.cluster.local`. Headless Service даёт стабильное DNS-имя StatefulSet. kube-proxy распределяет новые соединения к ClusterIP между доступными endpoint. Длительное соединение остаётся на выбранной реплике. Nginx использует DNS из своего Pod. Публичный путь к метрикам возвращает 404.

```bash
kubectl get nodes -o wide
kubectl -n finance get pods,svc,endpointslice -o wide
kubectl -n calico-system get pods -o wide
EXPECT_REPLICAS=3 ./scripts/verify.sh  # после ручного масштабирования
```

Имена Backend из HTTP-заголовка показывают распределение серии соединений. IP узлов и Pod сверяются с EndpointSlice. При недоступном порте в Docker Desktop проверьте `docker port finance-course-control-plane 30080/tcp`. Для дополнительной диагностики используется `kubectl -n finance port-forward --address 127.0.0.1 svc/frontend 8081:80`. Этот способ проходит через Kubernetes API и подходит для локального просмотра сайта. Проверку NodePort проводите на исходном порту 8080.

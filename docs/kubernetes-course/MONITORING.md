# Мониторинг и HPA

```mermaid
flowchart LR
  K["kubelet / cAdvisor"] --> M["Metrics Server"]
  M --> H["Metrics API / HPA"]
  H --> D["Deployment Backend"]
  K --> P["Prometheus"]
  API["FastAPI /metrics"] --> P
  KS["kube-state-metrics"] --> P
  P --> G["Grafana"]
```

`./scripts/install-monitoring.sh light` устанавливает Metrics Server и HPA. Доступны моментальные CPU/RAM через `kubectl top`, состояние узлов и Pod через Kubernetes API, HTTP-счётчики отдельной реплики через `diagnostics.sh`. В этом режиме нет хранилища временных рядов и Grafana. Для самоподписанных сертификатов kubelet kind в Metrics Server включён `--kubelet-insecure-tls`; это настройка лабораторного кластера.

`./scripts/install-monitoring.sh full` дополнительно развёртывает kube-prometheus-stack. Prometheus собирает cAdvisor, kube-state-metrics и метрики каждого Pod Backend. Grafana автоматически загружает панель `Finance App • Kubernetes`. Она показывает CPU, RAM, Running Pod, доступные реплики, перезапуски контейнеров, HTTP-запросы и ошибки, p95 времени API и состояние Ready узлов. История Prometheus ограничена 24 часами / 1 GB и хранится в временном томе учебного Pod.

```bash
kubectl -n finance-monitoring port-forward --address 127.0.0.1 svc/finance-observe-grafana 3001:80
```

Откройте <http://127.0.0.1:3001>. Имя пользователя — `admin`. Получите сгенерированный пароль локально командой `kubectl -n finance-monitoring get secret finance-observe-grafana -o jsonpath='{.data.admin-password}' | base64 -d`; выполните команду вне записи экрана. В Prometheus → Targets проверьте реплики Backend и cAdvisor; доступ через `kubectl -n finance-monitoring port-forward svc/finance-observe-prometheus 9090:9090` или сначала уточните имя `kubectl -n finance-monitoring get svc`.

HPA вычисляет среднюю загрузку CPU в процентах от request (`100m`) и поддерживает цель 60%, от 1 до 5 реплик. После ручных сценариев дайте HPA свести число реплик к одной; загрузку и масштабирование фиксируйте командой:

```bash
kubectl -n finance get hpa
kubectl -n finance top pod
./scripts/load-test.sh
```

Job вызывает существующий обработчик логина синтетической учётной записи в течение 210 секунд. Проверка bcrypt даёт CPU-нагрузку, ожидаемый HTTP 403 отображается на панели клиентских ошибок. Критерий — больше одной доступной реплики во время нагрузки и не менее 100 ожидаемых ответов Job. После снятия нагрузки HPA возвращается к минимуму с окном стабилизации 60 секунд и может потребовать ещё несколько циклов сбора метрик. Если роста нет, исследуйте `kubectl -n finance describe hpa backend`, `kubectl -n finance top pod`, условия Pod и квоты. Первым точкам `rate(...[2m])` требуется несколько успешных scrape.

## Сохранение метрик

`./scripts/diagnostics.sh` сохраняет снимок CPU/RAM узлов и Pod, EndpointSlice, события и сырой ответ `/metrics` Backend. Для временных рядов запустите port-forward Prometheus и сохраните ответы его API. Запросы остальных панелей находятся в `k8s/monitoring/finance-dashboard.json`.

```bash
export_dir="artifacts/kubernetes-course/prometheus-$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "$export_dir"
curl -fsSG http://127.0.0.1:9090/api/v1/query \
  --data-urlencode 'query=sum(rate(finance_http_requests_total[2m]))' \
  > "$export_dir/http-rate.json"
```

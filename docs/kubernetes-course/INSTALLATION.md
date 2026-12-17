# Развёртывание

## Рабочее окружение

На Windows 11 используйте WSL2, Linux containers в Docker Desktop и WSL Integration для своего дистрибутива. В Linux запустите Docker Engine с cgroup v2 и предоставьте текущему пользователю доступ к нему. Выполняйте команды из Bash. Для WSL рекомендуется хранить репозиторий в Linux-файловой системе. Установите kubectl, kind, Helm, Python 3, OpenSSL, curl и iproute2. Версии и ссылки приведены в [VERSIONS.md](VERSIONS.md).

Рекомендуемый исходный бюджет Docker Desktop: 4 vCPU, 6 ГиБ RAM и 20 ГиБ диска для облегчённого режима. Для полного мониторинга начните с 6 vCPU, 10 ГиБ RAM и 30 ГиБ диска. Фактическое потребление зависит от ОС и образов. Доступ к Docker Hub, GitHub, GHCR, PyPI, npm и реестрам Kubernetes требуется при первой сборке и развёртывании.

```bash
git clone --branch kubernetes-course https://github.com/dima55279/finance-app.git
cd finance-app
./scripts/init-env.sh
```

Скрипт один раз создаёт `.env` с двумя случайными значениями, с правами владельца. Сохраните этот файл до окончания работы со стендом. До создания кластера сравните адресные диапазоны с активными сетями по [NETWORKING.md](NETWORKING.md).

## Docker Compose

```bash
docker compose up --build -d
docker compose ps -a
python3 scripts/smoke.py
```

Откройте <http://127.0.0.1:8080>. Статус задачи `migration` должен быть `Exited (0)`; остальные сервисы продолжают работу. Для просмотра ошибок используйте `docker compose logs migration backend frontend`. После проверки освободите порт перед запуском kind командой `docker compose down`. Именованный том сохранится.

## Kubernetes

```bash
./scripts/check-environment.sh
./scripts/build-images.sh
./scripts/create-cluster.sh
./scripts/load-images.sh
./scripts/deploy.sh
./scripts/verify.sh
```

Откройте <http://127.0.0.1:8080>. Повторный запуск `deploy.sh` выполняет миграции до обновления Deployment и сохраняет действующий Secret. Чтобы выбрать количество реплик при первом развёртывании, задайте `FRONTEND_REPLICAS=2 BACKEND_REPLICAS=1 ./scripts/deploy.sh`. Укажите новое значение `IMAGE_TAG` при сборке, загрузке и развёртывании обновления. Перед включением HPA пройдите ручное масштабирование и обслуживание узла из [ADMINISTRATION.md](ADMINISTRATION.md).

```bash
export KUBECONFIG="$PWD/.kube/config"
kubectl config current-context
kubectl get nodes -o wide
kubectl -n finance get pod,deploy,sts,svc,job,pvc -o wide
./scripts/install-monitoring.sh light
# Для панелей Grafana и истории метрик
./scripts/install-monitoring.sh full
```

Ожидаемый контекст — `kind-finance-course`. Скрипты используют явный kubeconfig из `.kube/config`; вручную указывайте этот контекст в каждой сессии, где работаете со стендом. Настройка глобального kubeconfig не требуется.

## Локальная разработка

Для отдельного локального PostgreSQL создайте пользователя и базу `finance_app`. Укажите его параметры в `.env` (`POSTGRES_HOST`, `POSTGRES_PORT`, `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD`) и сгенерируйте JWT-ключ. Если локальная БД ранее создавалась через `create_all()`, см. [TROUBLESHOOTING.md](TROUBLESHOOTING.md).

```bash
poetry sync --no-root
poetry run alembic upgrade head
poetry run uvicorn app.main:app --reload
```

Во втором терминале выполните `npm ci` и `npm start`. CRA передаёт запросы `/api` локальному Backend. Для другого Backend задайте `FINANCE_DEV_API_TARGET=http://127.0.0.1:9000 npm start`. Для прямых междоменных вызовов укажите через запятую конкретные origin в `CORS_ORIGINS`, например `http://localhost:3000,http://127.0.0.1:3000`.

# Диагностика

| Симптом | Команда и действие |
|---|---|
| `Cannot connect to the Docker daemon` | `docker info`; запустите Linux Docker Engine или Docker Desktop с интеграцией WSL2. Проверьте права пользователя на Docker socket |
| Порт 8080 занят | Остановите Compose через `docker compose down` перед созданием kind. В Linux/WSL проверьте `ss -ltnp`; в Windows — `Get-NetTCPConnection -LocalPort 8080` |
| Ошибка kubeconfig | `export KUBECONFIG="$PWD/.kube/config"`, `kubectl config current-context`, `kind get clusters`. Пересоздайте локальный kubeconfig из `kind get kubeconfig --name finance-course`, если он утерян |
| Узлы NotReady, CoreDNS Pending | `kubectl -n tigera-operator logs deploy/tigera-operator`, `kubectl get tigerastatus`, `kubectl -n calico-system get pod`. Проверьте пересечения CIDR, поддержку VXLAN и доступ к реестрам |
| `ErrImageNeverPull` | Повторите `IMAGE_TAG=<тег> ./scripts/load-images.sh`. Сверьте тег в манифесте и в исходном образе |
| PostgreSQL не запускается | `kubectl -n finance logs postgres-0`, `kubectl -n finance describe pvc data-postgres-0`, `kubectl get storageclass`. Проверьте `standard`, узел PV и права UID/GID 70 |
| Alembic сообщает `DuplicateTable` | Старая локальная БД могла быть создана `create_all()` без Alembic. Сделайте дамп и сравните схему с `alembic upgrade e21ef8d9ab74 --sql`. Только после подтверждения полного соответствия первой ревизии в нужной БД выполните `alembic stamp e21ef8d9ab74`, затем `alembic upgrade head` |
| Миграция уникальности email отклонена | В старой базе проверьте количество групп дубликатов запросом `SELECT count(*) FROM (SELECT email FROM users GROUP BY email HAVING count(*) > 1) d;`. Перед повторной миграцией согласуйте исправление записей. Job завершится ошибкой, сохраняя исходные данные |
| Backend Ready 0, liveness проходит | `kubectl -n finance logs deployment/backend`, `kubectl -n finance get endpointslice`. Проверьте БД, Job, DNS и NetworkPolicy. После изменения пароля в конфигурации старый PVC сохраняет прежний пароль PostgreSQL |
| Nginx 502 | Проверьте готовность Backend, DNS из Frontend и порт сервиса. В Compose посмотрите `docker compose logs frontend backend migration` |
| HPA показывает `<unknown>` | `kubectl get apiservice v1beta1.metrics.k8s.io -o wide`, `kubectl -n kube-system logs deploy/metrics-server`, `kubectl -n finance top pods`. Дождитесь первых измерений и проверьте CPU request |
| Grafana без данных | Сверьте метки ServiceMonitor и Pod Prometheus, Targets, EndpointSlice и состояние kube-state-metrics. Для `rate` дождитесь нескольких измерений |
| Drain завис на PDB | `kubectl -n finance get pdb`, проверьте две готовые реплики и свободные ресурсы на оставшемся Worker. Скрипт возвращает узел в планирование даже при неудаче |
| Нужны данные после утраты Worker БД | Создайте новый стенд с новым PVC и восстановите проверенный дамп. Локальный PV связан с исходным Worker |
| База восстановления отличается | Остановите запись в учебную базу на время резервного копирования и повторите backup/restore. Сверка рассчитана на стабильный набор записей |

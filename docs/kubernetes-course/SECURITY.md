# Сетевая изоляция и права

Namespace `finance` использует Pod Security Admission в режиме `restricted`. Pod запускаются без root, Linux capabilities сброшены, повышение привилегий запрещено. Токен ServiceAccount для процессов приложения отключён. Роль оператора выдаётся отдельной ServiceAccount.

| Источник | Соединение | Результат |
|---|---|---|
| Браузер | локальный порт → Frontend 8080 | разрешено |
| Frontend | Backend 8000 | разрешено |
| Backend и Migration Job | PostgreSQL 5432 | разрешено |
| Frontend и посторонний Pod | PostgreSQL 5432 | запрещено |
| Посторонний Pod | Backend 8000 | запрещено |
| Pod пространства finance | CoreDNS TCP/UDP 53 | разрешено |
| Prometheus из finance-monitoring | Backend 8000, scrape /metrics | разрешено |
| Учебный Job нагрузки | Backend 8000 | разрешено |

Политики используют default-deny входа и выхода и явные разрешения. Политика работает на L3/L4. Разрешение для Prometheus ограничено namespace, меткой и портом; путь задаёт ServiceMonitor. Право создавать Pod или менять их метки в `finance` остаётся у администратора. Узловой трафик и `kubectl exec`/port-forward имеют собственную модель доступа. Проверки отрицательных сценариев проводятся из обычного Pod приложения.

Secret `finance-secrets` создаётся из локального `.env`. Backend и Job получают один JWT-ключ. PostgreSQL получает пароль без JWT-ключа. Kubernetes кодирует данные Secret в base64. Администратор кластера имеет доступ к этим значениям. Для смены ключа синхронно перезапустите реплики в окне обслуживания: прежние сессии станут недействительными. Смена пароля БД также требует смены роли в PostgreSQL. Изменение Secret само по себе её не выполняет.

```bash
identity=system:serviceaccount:finance:finance-operator
kubectl -n finance auth can-i list pods --as "$identity"
kubectl -n finance auth can-i get pods --subresource=log --as "$identity"
kubectl -n finance auth can-i list deployments --as "$identity"
kubectl -n finance auth can-i list services --as "$identity"
kubectl -n finance auth can-i delete pods --as "$identity"
kubectl -n finance auth can-i get secrets --as "$identity"
kubectl -n kube-system auth can-i list pods --as "$identity"
```

Первые четыре результата — `yes`, последние три — `no`. Команды impersonation исполняет администратор. Скрипт `verify.sh` сохраняет результат и сетевые проверки. Никогда не прикладывайте к отчёту `.env`, kubeconfig, содержимое Secret, JWT или архив БД.

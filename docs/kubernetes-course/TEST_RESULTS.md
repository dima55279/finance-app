# Фактические результаты

Дата проверки — 17 декабря 2026 года. Окружение — Windows 11 / WSL2 x86_64 с ограниченным сетевым доступом. Результаты PostgreSQL в single-user описывают схему и её ограничения. Эксплуатационные сценарии проверяются на работающем стенде по [TEST_PLAN.md](TEST_PLAN.md).

| Проверка | Статус | Фактический результат |
|---|---|---|
| Установка зависимостей Frontend | PASS | `npm ci --offline` установил 1345 пакетов из локального кэша |
| Сборка Frontend | PASS | `npm run build` с Node 24.21.0 сформировал production-сборку. CRA сообщил о прежних предупреждениях ESLint и Browserslist |
| Тест Frontend | PASS | 1 новый тест префиксов RTK Query прошёл; исходных тестов в репозитории не было |
| Служебные механизмы Backend | PASS | 2 теста на Python 3.14.4 в доступном окружении: liveness, readiness 503 при недоступной БД, HTTP-счётчик и histogram, проверка JWT в отдельных процессах с общим и отличным ключом |
| Alembic и модели | PASS | SQL обеих ревизий выполнен на PostgreSQL 14.25 в режиме single-user. БД содержит `alembic_version`, три таблицы и `users_email_key`. Сверка типов, nullable, PK, FK и уникальных ограничений с DDL моделей дала 0 различий |
| Poetry и Compose | PASS | `poetry check --lock` и `docker compose config --quiet` завершились с кодом 0 |
| Манифесты | PASS | 29 объектов прошли строгие JSON-схемы Kubernetes 1.36.4. YAML kind, значения Helm и ServiceMonitor разобраны YAML-парсером. Bash прошёл `bash -n`, Python — `compileall` |
| Существующие тесты Backend | BLOCKED | 23 теста собраны, все прерваны на соединении с БД в setup. Попытки открыть локальный TCP и Unix-сокет PostgreSQL получили `Operation not permitted` |
| Живая миграция и `alembic check` | BLOCKED | Alembic в режиме online не смог создать сетевой сокет. Схема сверена штатным PostgreSQL в single-user |
| Сборка Docker-образов | BLOCKED | Обе команды `docker build` завершились отказом в доступе к `/var/run/docker.sock` |
| Запуск Docker Compose и browser → Nginx → Backend → БД | BLOCKED | `docker compose up --build -d` не получил доступ к Docker API |
| kind, Calico, Kubernetes server dry-run | BLOCKED | В окружении отсутствуют kind, kubectl и Helm, Docker daemon недоступен |
| Регистрация, логин, CRUD, чтение из БД и конкурентная регистрация через ingress | BLOCKED | Подготовлен `smoke.py`. Требуется доступный Compose или kind |
| DNS/CoreDNS, EndpointSlice, NodePort, балансировка, NetworkPolicy и RBAC | BLOCKED | Подготовлен `verify.sh`; выполнение требует активного API-сервера и CNI |
| Ручное масштабирование, замена Pod, drain, RollingUpdate и rollback | BLOCKED | Сценарии `lifecycle.sh` требуют работающий стенд |
| Metrics Server, HPA, Prometheus и Grafana | BLOCKED | Требуются работоспособный кластер и доступ к образам и чартам |
| Сохранение после перезапуска PostgreSQL, `pg_dump` и восстановление | BLOCKED | Сценарии требуют работающий StatefulSet PostgreSQL |
| Ручной браузерный чек-лист и скриншоты стенда | NOT_VERIFIED | Рабочий запуск приложения в окружении недоступен |

Демонстрационные логи выгружаются скриптами в [каталог артефактов](../../artifacts/kubernetes-course/README.md). При запуске на другом компьютере оформите результаты отдельной таблицей с датой, версиями и ссылками на полученные файлы.

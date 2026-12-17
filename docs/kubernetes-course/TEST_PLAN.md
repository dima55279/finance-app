# Программа и методика испытаний

Заполняйте [TEST_RESULTS.md](TEST_RESULTS.md) по фактическому выполнению. Используйте `PASS`, `FAIL`, `NOT_VERIFIED` или `BLOCKED`. Сохраняйте журналы и выходные коды с указанием версии стенда и времени запуска.

| Проверка | Как выполнить | Ожидаемый результат |
|---|---|---|
| Backend без БД | `poetry run pytest -q tests` | Liveness доступен при отсутствии БД, readiness 503, HTTP-метрики и межпроцессная проверка JWT |
| Существующий Backend | Создать отдельную чистую БД `finance_app_test_db`; передать `TEST_POSTGRES_USER`, `TEST_POSTGRES_PASSWORD`, при необходимости `TEST_POSTGRES_HOST` и `TEST_POSTGRES_PORT`; `poetry run pytest -q app/tests` | Успешны исходные тесты авторизации, пользователей, категорий и операций. Фикстура удаляет строки в указанной тестовой БД |
| Frontend | `npm ci`, `CI=true npm test -- --watchAll=false --runInBand`, `npm run build` | Тест проверяет префиксы RTK Query, сборка проходит |
| Образы и Compose | `./scripts/build-images.sh`, `docker compose config --quiet`, `docker compose up --build -d`, `python3 scripts/smoke.py` | Сборка обоих образов, миграция завершилась, HTTP и базовые бизнес-сценарии успешны |
| YAML и серверная схема | `kubectl apply --dry-run=server -f k8s/07-backend.yaml -f k8s/04-network.yaml` после создания пространства; для Job `kubectl create --dry-run=server -f k8s/migration-job.yaml` | Ресурсы приняты API 1.36; аналогично проверить остальные ресурсы, включая ServiceMonitor после Helm |
| Миграции | `kubectl -n finance get job`, `kubectl -n finance logs job/<имя>`, `kubectl -n finance exec deploy/backend -- alembic check` | Job завершилась; Alembic сообщает об отсутствии операций autogenerate. При повторном деплое состояние схемы сохраняется |
| Приложение и сеть | `./scripts/verify.sh` | Положительные и отрицательные проверки HTTP, DNS, NetworkPolicy и RBAC; синтетическая операция читается из БД и конкурентная регистрация сохраняет одну запись |
| Несколько реплик | `./scripts/lifecycle.sh manual --confirm=finance-course`, затем `EXPECT_REPLICAS=3 ./scripts/verify.sh` | Три доступные реплики на двух Worker, идентификаторы всех трёх видны в HTTP, один JWT действует в серии запросов |
| Эксплуатация | Последовательно выполнить `replace`, `drain`, `rollout`, `persistence`, `db.sh backup`, `db.sh restore` по [ADMINISTRATION.md](ADMINISTRATION.md) | Срабатывает каждый критерий сценария и записываются артефакты |
| Мониторинг и HPA | `./scripts/install-monitoring.sh full`, `./scripts/load-test.sh`, `./scripts/diagnostics.sh` | Панель показывает метрики, HPA увеличивает число доступных реплик, в папке артефактов есть журнал масштабирования |
| Браузер | Пройти ручной чек-лист ниже на Compose и kind | Сохранились пользовательские экраны и сценарии |

## Ручная проверка браузера

- Открыть приложение, страницу регистрации, затем напрямую открыть `/profile` и обновить вкладку. SPA загружается по глубоким ссылкам.
- Зарегистрировать отдельного учебного пользователя. Выйти, затем войти правильным паролем. Попробовать неправильный пароль.
- В профиле создать категорию с цветом и типом. Добавить операцию с этой категорией и проверить её в списке и на графике.
- Изменить категорию или операцию, перезагрузить страницу и убедиться, что изменения сохранены. Проверить настройку бюджетного лимита.
- Удалить одну вспомогательную синтетическую операцию и сохранить исходную учебную операцию для проверки перезапуска БД.
- После пересоздания `postgres-0` снова войти и открыть сохранённую операцию. Зафиксировать узел, UID Pod и PVC отдельно от экрана приложения.

## Автоматизированная проверка в Chromium

Запустите приложение на локальном порту 8080. Playwright устанавливается отдельно в игнорируемый каталог стенда.

```bash
npm install --prefix .kube/browser --no-audit --no-fund playwright-core@1.66.0
node .kube/browser/node_modules/playwright-core/cli.js install chromium
node scripts/browser-check.cjs
```

Сценарий записывает в `artifacts/kubernetes-course/browser.*/profile.png` снимок профиля с синтетическими записями. На Linux установите системные библиотеки Chromium, если их ещё нет.

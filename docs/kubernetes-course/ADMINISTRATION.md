# Эксплуатационные сценарии

Выполняйте команды в контексте `kind-finance-course` с синтетическими данными. Перед удалением Pod, обновлением и обслуживанием узла сценарий требует параметр `--confirm=finance-course`. Запуски сохраняются в `artifacts/kubernetes-course/`.

| Сценарий | Команда | Критерий | Диагностика |
|---|---|---|---|
| Ручное масштабирование | `./scripts/lifecycle.sh manual --confirm=finance-course` | 1 → 3 доступные реплики, оба Worker, HTTP-ответы трёх Pod | `kubectl -n finance describe deploy/backend`, квоты, Pending Pod |
| HPA | `./scripts/install-monitoring.sh light`, затем `./scripts/load-test.sh` | HPA стартует с одной реплики, минимум две доступны под нагрузкой | `kubectl -n finance describe hpa/backend`, `kubectl -n finance top pods` |
| Самовосстановление Pod | `./scripts/lifecycle.sh replace --confirm=finance-course` | Старый Pod исчез, Deployment снова доступен, readiness проходит | `kubectl -n finance get events --sort-by=.metadata.creationTimestamp` |
| Cordon/drain/uncordon | `./scripts/lifecycle.sh drain --confirm=finance-course` | Активные Frontend и Backend покидают выбранный Worker, сайт отвечает, узел возвращён к планированию | `kubectl -n finance get pdb -o wide`, `kubectl describe node` |
| Распределение реплик | `kubectl -n finance get pod -l app=backend -o wide` | После ручного масштабирования задействованы оба Worker | Проверить метки `finance-course/worker`, taints и доступный CPU/RAM |
| RollingUpdate и rollback | Собрать v2 по инструкции ниже и выполнить `./scripts/lifecycle.sh rollout --confirm=finance-course course-v2` | Новая версия подтверждается заголовком readiness, затем подтверждаются старый образ и версия. HTTP-пробы успешны в оба перехода | `kubectl -n finance rollout history deploy/backend`, события и ReplicaSet |
| Пересоздание PostgreSQL | `./scripts/lifecycle.sh persistence --confirm=finance-course` | UID Pod меняется, UID PVC прежний, значения и контрольная сумма синтетических операций совпадают | `kubectl -n finance describe pod postgres-0`, PVC и `nodeAffinity` его PV |
| Резервное копирование | `./scripts/db.sh backup` | Получен архив, `pg_restore --list` читает оглавление | Свободное место на хосте, состояние PostgreSQL, версия клиента |
| Тестовое восстановление | `./scripts/db.sh restore /путь/из/вывода/backup` | Новая БД `finance_restore_*`, совпадают версия схемы, количество записей и контрольная сумма учебных операций | Использовать имя тестовой базы из вывода, статус архива и stderr `pg_restore` |

Если HPA уже включён, ручной сценарий требует приостановки HPA. В учебном namespace можно удалить его командой `kubectl --context kind-finance-course -n finance delete hpa backend` и вернуть командой `kubectl --context kind-finance-course apply -f k8s/hpa.yaml`. После ручных сценариев без HPA уменьшить число реплик можно командой `kubectl -n finance scale deployment/backend --replicas=1`.

Drain выбирает Worker без локального тома и выселяет только отмеченные Pod Frontend/Backend через Eviction API. Системные Pod и БД продолжают работу. Для сценария нужны минимум две доступные реплики каждого Deployment. PDB разрешает добровольное прерывание до одной доступной реплики. Топологическое распределение использует `ScheduleAnyway` и допускает работу на одном Worker во время обслуживания. После uncordon существующие Pod автоматически не перераспределяются. Следующее создание или обновление реплик позволяет планировщику снова выровнять размещение.

## Обновление и откат

```bash
IMAGE_TAG=course-v2 ./scripts/build-images.sh
IMAGE_TAG=course-v2 ./scripts/load-images.sh
./scripts/lifecycle.sh rollout --confirm=finance-course course-v2
```

Образ v2 получает новый идентификатор сборки и демонстрирует смену образа без изменения бизнес-функций. Для реального релиза используйте новый тег и команды сборки, загрузки, развёртывания с одинаковым `IMAGE_TAG`. Для ручного отката Deployment — `kubectl -n finance rollout undo deployment/backend` и `kubectl -n finance rollout status deployment/backend`. История Deployment не откатывает миграции БД.

## Данные и очистка

Сначала создайте синтетические записи через `./scripts/verify.sh`, затем на время сравнения результатов не добавляйте записи вручную. Архивы помещаются в `.kube/backups/` с правами владельца. Тестовая база остаётся доступной для проверки, а Backend продолжает использовать `finance_app`.

```bash
./scripts/diagnostics.sh
./scripts/delete-cluster.sh --confirm=finance-course
```

Последняя команда удаляет кластер и его локальные тома. Скопируйте нужные отчёты и дамп перед запуском. Docker-образы и результаты остаются на хосте.

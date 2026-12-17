# Скриншоты для курсовой работы

- [ ] Три узла в `kubectl get nodes -o wide`, имена, роли, IP и Ready.
- [ ] Pod, Service, EndpointSlice, StatefulSet и Bound PVC в namespace `finance`.
- [ ] Calico в `calico-system` и DNS-ответы для Backend и PostgreSQL.
- [ ] Finance App на `127.0.0.1:8080`: категория, тестовая операция и график.
- [ ] Завершившаяся Job Alembic и проверка версии схемы.
- [ ] Разрешённый Frontend → Backend и Backend → PostgreSQL, запрещённые соединения из Frontend и контрольного Pod.
- [ ] Положительные и отрицательные команды `kubectl auth can-i` для оператора.
- [ ] Ручное масштабирование с одной до трёх реплик и их размещение по Worker.
- [ ] HPA до нагрузки и под нагрузкой, CPU запросы/потребление и число доступных реплик.
- [ ] Панель Grafana с CPU, RAM, Ready, количеством реплик и рестартов, запросами, 403 и p95.
- [ ] Удалённый и заменивший его Pod, события ReplicaSet и новое имя.
- [ ] Состояние SchedulingDisabled во время drain и Ready после uncordon.
- [ ] ReplicaSet и версии Backend на этапах RollingUpdate и rollback.
- [ ] Новый UID `postgres-0` при прежнем UID PVC и неизменной учебной операции.
- [ ] Итоги `pg_dump` и восстановления в `finance_restore_*`, совпавшие счётчики и контрольная сумма.

Снимайте фактическое состояние после запуска. Исключайте из кадра токены, пароли, реальные финансовые данные и содержимое дампа.

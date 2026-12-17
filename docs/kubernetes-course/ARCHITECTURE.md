# Архитектура Finance App

Фронтенд React сохраняет существующие экраны, состояние Redux Toolkit и графики Chart.js. Браузер посылает запросы к собственному origin по пути `/api`. Nginx отдаёт сборку React, поддерживает переходы на маршруты SPA и передаёт запросы FastAPI. PostgreSQL хранит пользователей, категории и операции. Alembic управляет схемой.

```mermaid
flowchart LR
  Browser["Браузер"] -->|"HTTP 127.0.0.1:8080"| Nginx["Frontend · Nginx + React"]
  Nginx -->|"backend:8000"| FastAPI["Backend · FastAPI"]
  FastAPI -->|"postgres:5432"| PostgreSQL[(PostgreSQL)]
  Migration["Alembic Job"] -->|"Миграции под блокировкой PostgreSQL"| PostgreSQL
  PostgreSQL --> PVC[(PVC data-postgres-0)]
  Secret["Secret finance-secrets"] --> FastAPI
  Secret --> Migration
  Secret --> PostgreSQL
```

```mermaid
sequenceDiagram
    participant B as Браузер
    participant N as Nginx
    participant A as FastAPI
    participant P as PostgreSQL
    B->>N: GET /api/operation + Bearer JWT
    N->>A: GET /operation через ClusterIP
    A->>A: Проверка JWT общим ключом
    A->>P: SELECT операций пользователя
    P-->>A: Строки
    A-->>N: JSON
    N-->>B: HTTP 200
```

Реплики Backend используют один JWT-ключ и отдельные локальные пулы подключения. Обработчики входа и регистрации возвращают подключение чтения в пул перед вычислением bcrypt. Каждый Uvicorn обслуживает один процесс. Kubernetes оставляет 10 секунд перед SIGTERM для распространения изменений EndpointSlice. После SIGTERM Uvicorn завершает активные запросы с бюджетом 20 секунд, затем приложение закрывает пул. Общий бюджет завершения Pod составляет 35 секунд. `/health/live` проверяет процесс. `/health/ready` выполняет `SELECT 1` с общим таймаутом 2 с. Временная недоступность БД выводит реплику из EndpointSlice без намеренного рестарта процесса. Регистрация опирается на уникальное ограничение БД, включая одновременные запросы к разным репликам.

Bootstrap запускает PostgreSQL, ждёт Ready, создаёт Job и ждёт её завершения до запуска Deployment. Блокировка PostgreSQL сериализует отдельные запуски миграций, включая повторы Job. Обновления схемы действующего стенда должны оставаться совместимыми со старой версией приложения, которая ещё обслуживает запросы во время Job.

```mermaid
flowchart TB
  D["Deployment · stateless"] --> A["Pod на Worker 1"]
  D --> B["Pod на Worker 2"]
  A -->|"Pod удалён"| R["ReplicaSet создаёт замену"]
  B -->|"Пока Worker 1 обслуживается"| R
  S["StatefulSet · postgres-0"] --> V["PVC с привязкой к Worker"]
  F["Потеря этого Worker"] --> T["Новый стенд / том + восстановление из дампа"]
  V -->|"Пересоздание Pod на том же Worker"| S
```

Control Plane и БД представлены по одному экземпляру. Локальный PV kind сохраняет данные при пересоздании Pod на своём узле. Потеря этого узла или Docker-контейнера узла может сделать PV недоступным. Пулы и PDB применяются к уровню приложения. Для восстановления БД нужен дамп, сохранённый вне кластера.

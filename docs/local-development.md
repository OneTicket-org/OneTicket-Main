# Local development

Copy-and-paste commands for **PowerShell** and **Bash** (Linux, macOS, Git Bash), run from the `OneTicket-Main` folder unless stated otherwise. Where the two shells differ there is one block for each; a block labelled `sh` works unchanged in both. Image releases are described in [deployment.md](docs/deployment.md).

## Names and ports

| Service (`<service>`) | HTTP port | Database (`<db>`)     | Local DB port | DB user, password and name | Stack  |
| ----------------------- | --------- | ----------------------- | ------------- | -------------------------- | ------ |
| `catalogue`           | 8081      | `catalogue-db`        | 5433          | `catalogue`              | Kotlin |
| `payments`            | 8082      | `payments-db`         | 5434          | `payments`               | Kotlin |
| `notifications`       | 8083      | `notifications-db`    | 5435          | `notifications`          | Kotlin |
| `inventory-orders`    | 8084      | `inventory-orders-db` | 5436          | `inventory_orders`       | Rust   |
| `ticketing`           | 8085      | `ticketing-db`        | 5437          | `ticketing`              | Rust   |

Passwords are the development defaults; a `.env` file can override them. Gateway and Frontend are not in `compose.yaml` yet. The demo page is at [http://localhost:5173](http://localhost:5173).

## Compose files

| File                      | Effect                                                                                                      |
| ------------------------- | ----------------------------------------------------------------------------------------------------------- |
| `compose.yaml`          | **Published** GHCR images at the pinned versions. Does not contain your local code. No database ports |
| `compose.dev.yaml`      | Builds the services from `services/*` (submodules) and publishes the databases on `127.0.0.1`           |
| `compose.siblings.yaml` | Builds from the repositories cloned **next to** `OneTicket-Main` instead                            |

### Choose once per terminal

Set `COMPOSE_FILE` so you do not have to repeat the `-f` options. **All commands in this guide rely on it.** Run one of the following.

Code from sibling repositories (recommended if you cloned them individually):

PowerShell:

```powershell
$env:COMPOSE_FILE = "compose.yaml;compose.dev.yaml;compose.siblings.yaml"
```

Bash:

```bash
export COMPOSE_PATH_SEPARATOR=";"
export COMPOSE_FILE="compose.yaml;compose.dev.yaml;compose.siblings.yaml"
```

Code from the submodules in `services/`:

PowerShell:

```powershell
$env:COMPOSE_FILE = "compose.yaml;compose.dev.yaml"
```

Bash:

```bash
export COMPOSE_PATH_SEPARATOR=";"
export COMPOSE_FILE="compose.yaml;compose.dev.yaml"
```

Published images only:

PowerShell:

```powershell
$env:COMPOSE_FILE = "compose.yaml"
```

Bash:

```bash
export COMPOSE_FILE="compose.yaml"
```

The Bash blocks set `COMPOSE_PATH_SEPARATOR` because the default separator depends on the operating system: `:` on Linux and macOS, `;` on Windows, including Git Bash.

> If you start from local code and later run `up` without those files, Compose recreates the containers from the published images.

## Where the code comes from

A sibling repository (`..\OneTicket-Catalogue`) and its submodule (`services\catalogue`) are **two separate copies**, even on the same branch. The build uses the files on disk in the chosen folder, committed or not.

### Sibling repositories

`compose.siblings.yaml` expects this layout:

```
folder/
  OneTicket-Main/
  OneTicket-Catalogue/
  OneTicket-InventoryOrders/
  OneTicket-Notifications/
  OneTicket-Payments/
  OneTicket-Ticketing/
```

Every service to be built needs a `Dockerfile` on its current branch. To list them:

PowerShell:

```powershell
Get-ChildItem ..\OneTicket-*\Dockerfile
```

Bash:

```bash
ls ../OneTicket-*/Dockerfile
```

### Submodules

First commit and push from the repository you worked in, then update the submodule:

```sh
git submodule update --init
git -C services/catalogue fetch
git -C services/catalogue switch <branch>
git -C services/catalogue pull
```

Do not commit in `OneTicket-Main` the submodule pointer changes made for local testing.

To list the Dockerfiles:

PowerShell:

```powershell
Get-ChildItem services\*\Dockerfile
```

Bash:

```bash
ls services/*/Dockerfile
```

## Common tasks

### Start the whole platform

```sh
docker compose up -d --build
docker compose ps
```

The first build is slow; later ones use the cache. There is no need to run `down` first: Compose recreates only what changed. If a service has no `Dockerfile`, start only the others by name.

### Rebuild a service after changing its code

```sh
docker compose up -d --build <service>
```

### Run one service from the IDE

Its database and infrastructure run in Docker, the service runs outside. First stop its container to free the HTTP port:

```sh
docker compose stop <service>
```

Start its database:

```sh
docker compose up -d <db>
```

If the service uses them, start the infrastructure too:

```sh
docker compose up -d rabbitmq redis keycloak
```

Then run the block for your service **from that service's repository folder**. The database URLs of the Rust services use `127.0.0.1`, not `localhost`: the ports are published on IPv4 only. If a service needs more variables, see its README. In IntelliJ, the Gradle `bootRun` task and the Spring Boot run configuration have separate environment variables.

#### Catalogue

PowerShell:

```powershell
$env:SPRING_DATASOURCE_URL = "jdbc:postgresql://localhost:5433/catalogue"
$env:SPRING_DATASOURCE_USERNAME = "catalogue"
$env:SPRING_DATASOURCE_PASSWORD = "catalogue"
$env:SERVER_PORT = "8081"
.\gradlew.bat bootRun
```

Bash:

```bash
export SPRING_DATASOURCE_URL="jdbc:postgresql://localhost:5433/catalogue"
export SPRING_DATASOURCE_USERNAME="catalogue"
export SPRING_DATASOURCE_PASSWORD="catalogue"
export SERVER_PORT="8081"
./gradlew bootRun
```

#### Payments

PowerShell:

```powershell
$env:SPRING_DATASOURCE_URL = "jdbc:postgresql://localhost:5434/payments"
$env:SPRING_DATASOURCE_USERNAME = "payments"
$env:SPRING_DATASOURCE_PASSWORD = "payments"
$env:SERVER_PORT = "8082"
.\gradlew.bat bootRun
```

Bash:

```bash
export SPRING_DATASOURCE_URL="jdbc:postgresql://localhost:5434/payments"
export SPRING_DATASOURCE_USERNAME="payments"
export SPRING_DATASOURCE_PASSWORD="payments"
export SERVER_PORT="8082"
./gradlew bootRun
```

#### Notifications

PowerShell:

```powershell
$env:SPRING_DATASOURCE_URL = "jdbc:postgresql://localhost:5435/notifications"
$env:SPRING_DATASOURCE_USERNAME = "notifications"
$env:SPRING_DATASOURCE_PASSWORD = "notifications"
$env:SERVER_PORT = "8083"
.\gradlew.bat bootRun
```

Bash:

```bash
export SPRING_DATASOURCE_URL="jdbc:postgresql://localhost:5435/notifications"
export SPRING_DATASOURCE_USERNAME="notifications"
export SPRING_DATASOURCE_PASSWORD="notifications"
export SERVER_PORT="8083"
./gradlew bootRun
```

#### Inventory & Orders

PowerShell:

```powershell
$env:DATABASE_URL = "postgres://inventory_orders:inventory_orders@127.0.0.1:5436/inventory_orders"
$env:INVENTORYORDERS_PORT = "8084"
$env:INVENTORYORDERS_CORS_ORIGINS = "http://localhost:5173"
cargo run
```

Bash:

```bash
export DATABASE_URL="postgres://inventory_orders:inventory_orders@127.0.0.1:5436/inventory_orders"
export INVENTORYORDERS_PORT="8084"
export INVENTORYORDERS_CORS_ORIGINS="http://localhost:5173"
cargo run
```

#### Ticketing

PowerShell:

```powershell
$env:DATABASE_URL="postgres://ticketing:ticketing@127.0.0.1:5437/ticketing"
$env:TICKETING_PORT = "8085"
$env:TICKETING_CORS_ORIGINS = "http://localhost:5173"
cargo run
```

Bash:

```bash
export DATABASE_URL="postgres://ticketing:ticketing@127.0.0.1:5437/ticketing"
export TICKETING_PORT="8085"
export TICKETING_CORS_ORIGINS="http://localhost:5173"
cargo run
```

### Load demo data

With `catalogue` and `inventory-orders` running. The script is a Bash script, so from PowerShell it is run through Git Bash (default install path shown).

PowerShell:

```powershell
& "C:\Program Files\Git\bin\bash.exe" docs/milestones/milestone3/seed.sh
```

Bash:

```bash
bash docs/milestones/milestone3/seed.sh
```

If you get an error mentioning `pipefail` or `\r`, convert the script from CRLF to LF in your editor.

### Wipe the data of a single database

The other containers keep running. Example for Catalogue:

```sh
docker compose stop catalogue
docker compose rm -sf catalogue-db
docker volume rm oneticket_catalogue-db-data
docker compose up -d catalogue
```

For another service replace `catalogue` with `<service>`; the volume is `oneticket_<db>-data`. The database is recreated empty and the migrations run again when the service starts.

### Empty only some tables

List the tables:

```sh
docker compose exec catalogue-db psql -U catalogue -d catalogue -c "\dt"
```

Empty the ones you need:

```sh
docker compose exec catalogue-db psql -U catalogue -d catalogue -c "TRUNCATE events, venues, idempotency_keys RESTART IDENTITY CASCADE;"
```

For other services change `<db>`, user, database name and tables. Never empty the migration history table (`flyway_schema_history` in Kotlin, `_sqlx_migrations` in Rust).

### Re-import the Keycloak realm

Needed after changing `infra/keycloak/oneticket-realm.json` or a client secret.

```sh
docker compose stop keycloak
docker compose rm -sf keycloak keycloak-db
docker volume rm oneticket_keycloak-db-data
docker compose up -d keycloak
```

### Stop and restart

Stop, keeping containers and data:

```sh
docker compose stop
```

Start again:

```sh
docker compose start
```

Remove containers and network, keeping data:

```sh
docker compose down
```

Remove the volumes too. This **deletes all data** (databases, Keycloak, RabbitMQ, RustFS); images are kept:

```sh
docker compose down -v
```

### Logs and diagnostics

Follow the logs of a service:

```sh
docker compose logs -f --tail 100 <service>
```

Show the state of all containers:

```sh
docker compose ps -a
```

Show the final configuration after the files are merged:

```sh
docker compose config
```

Open a database shell:

```sh
docker compose exec <db> psql -U <user> -d <database>
```

### Force a clean build

```sh
docker compose build --no-cache <service>
docker compose up -d <service>
```

### Update the published images

PowerShell:

```powershell
$env:COMPOSE_FILE = "compose.yaml"
git pull
docker compose pull
docker compose up -d
```

Bash:

```bash
export COMPOSE_FILE="compose.yaml"
git pull
docker compose pull
docker compose up -d
```

## Troubleshooting

| Symptom                                             | Likely cause                                                          | Fix                                                                                   |
| --------------------------------------------------- | --------------------------------------------------------------------- | ------------------------------------------------------------------------------------- |
| `Connection refused` to the database from the IDE | Database not started, `compose.dev.yaml` not included, or wrong URL | `docker compose ps`; check `SPRING_DATASOURCE_URL` or `DATABASE_URL` and the port in the table; use `127.0.0.1` for the Rust services |
| `port is already allocated` or port in use        | The container and the IDE process use the same port                   | `docker compose stop <service>`                                                     |
| `password authentication failed`                  | The volume was created with a different password                      | Wipe that database                                                                    |
| Migration error after switching branch or version   | The database holds a schema from other code                           | Wipe that database                                                                    |
| Changes are not visible                             | `--build` missing, or the build uses the other copy of the code     | Run `docker compose config` and check `context:`                                  |
| `pull access denied` or image not found           | Version not published, or private package                             | Build from local code, see [deployment.md](docs/deployment.md)                         |

## Tests

From the service folder.

Kotlin services (Docker must be running for Testcontainers; Compose is not needed):

PowerShell:

```powershell
.\gradlew.bat test
```

Bash:

```bash
./gradlew test
```

Rust services (see the service README for any dependency):

```sh
cargo test
```

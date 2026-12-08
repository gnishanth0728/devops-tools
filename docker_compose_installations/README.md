# Docker Compose Installations

Run the services you need separately on an Ubuntu host with Docker Engine and
the Docker Compose plugin. Install Docker with option `2` in the main menu,
then log out and back in so you can use Docker without `sudo`. Run the commands
below from the repository root.

These are starter configurations, not production deployments. Images use
moving tags: pin and test versions, plan upgrades and backups, and review each
product's security and resource requirements before production use. Jenkins,
SonarQube, Artifactory, and Nexus can require substantial memory and disk;
running them together requires a suitably sized host.

## Start a Service

Use the Compose file for the service you want:

| Service | File | Local address | Port variable |
| --- | --- | --- | --- |
| Jenkins | `jenkins/compose.yaml` | http://localhost:8080 | `JENKINS_PORT` |
| SonarQube and PostgreSQL | `sonarqube/compose.yaml` | http://localhost:9000 | `SONARQUBE_PORT` |
| JFrog Artifactory OSS | `jfrog/compose.yaml` | http://localhost:8082 | `ARTIFACTORY_PORT` |
| Sonatype Nexus | `nexus/compose.yaml` | http://localhost:8081 | `NEXUS_PORT` |
| Prometheus | `prometheus_grafana/compose.yaml` | http://localhost:9090 | `PROMETHEUS_PORT` |
| Grafana | `prometheus_grafana/compose.yaml` | http://localhost:3000 | `GRAFANA_PORT` |
| Portainer | `portainer/compose.yaml` | https://localhost:9443 | `PORTAINER_PORT` |

For example, start Jenkins with:

```bash
docker compose -f docker_compose_installations/jenkins/compose.yaml up -d
```

Replace `jenkins` with the directory from the table to start another stack.
SonarQube and Prometheus/Grafana need passwords first, as described below.
If a port is already in use, set its variable before starting the service, for
example `JENKINS_PORT=8180 docker compose -f docker_compose_installations/jenkins/compose.yaml up -d`.
The host installers for Jenkins and SonarQube may already use ports 8080 and
9000.

Interfaces listen on localhost only. On a remote EC2 instance, connect through
SSH port forwarding, for example:

```bash
ssh -L 8080:127.0.0.1:8080 ubuntu@EC2_PUBLIC_IP
```

Then open http://localhost:8080 on your computer. Replace the port and SSH
destination as needed. Do not expose these services to the public internet
without proper authentication, TLS, and restricted network access.

## First-Time Setup

### Jenkins

After starting Jenkins, get the initial administrator password:

```bash
docker compose -f docker_compose_installations/jenkins/compose.yaml exec jenkins cat /var/jenkins_home/secrets/initialAdminPassword
```

Open Jenkins and follow its setup wizard. Keep the password private.

### SonarQube

SonarQube uses a PostgreSQL container with persistent storage. Set a strong
database password in your shell before starting it:

```bash
read -r -s -p 'Database password: ' SONAR_DB_PASSWORD; printf '\n'
export SONAR_DB_PASSWORD
docker compose -f docker_compose_installations/sonarqube/compose.yaml up -d
```

Use the same password for subsequent Compose commands in a new shell. Changing
the variable alone does not change the password in an existing database.
Environment variables are visible to users who can inspect Docker containers;
protect Docker access. Sign in with `admin` / `admin` and change the password
when prompted.

SonarQube's Elasticsearch also needs host settings, including
`vm.max_map_count` of at least `524288` and `fs.file-max` of at least `131072`.
Check `sysctl vm.max_map_count fs.file-max` and consult the
[SonarQube Linux requirements](https://docs.sonarsource.com/sonarqube-server/server-installation/pre-installation/linux)
to make any required changes persistent. The Compose file sets container file
and process limits. Allow at least 4 GiB usable RAM for SonarQube; more is
needed for production and other services.

### JFrog Artifactory and Sonatype Nexus

Start the appropriate stack, open its local address, and complete its setup
wizard. Check JFrog's current image, edition, and license requirements for your
use case. To get the initial Nexus administrator password:

```bash
docker compose -f docker_compose_installations/nexus/compose.yaml exec nexus cat /nexus-data/admin.password
```

Keep initial credentials private and change them during setup. Both services
may take several minutes to start.

### Prometheus and Grafana

Choose a strong Grafana administrator password before starting the stack:

```bash
read -r -s -p 'Grafana admin password: ' GRAFANA_ADMIN_PASSWORD; printf '\n'
export GRAFANA_ADMIN_PASSWORD
docker compose -f docker_compose_installations/prometheus_grafana/compose.yaml up -d
```

Sign in to Grafana as `admin` using that password. The password is used when
Grafana first creates its database; changing the variable later does not reset
an existing account. Prometheus is already configured as a Grafana data source.
Initially Prometheus only scrapes itself; add targets to
`prometheus_grafana/prometheus.yml` and restart Prometheus to monitor other
services or hosts. No dashboards or host exporters are installed automatically.

### Portainer

Open https://localhost:9443 and follow the setup wizard. Portainer uses a
self-signed certificate by default. If a setup token is requested, find
`setup_token=` in `docker compose -f docker_compose_installations/portainer/compose.yaml logs portainer`
and complete setup promptly. Keep the token private.

Portainer mounts the Docker socket and can control the Docker host. Only grant
access to trusted administrators. The optional Edge agent port is not exposed.

## Trivy Scans

Trivy runs on demand, not as a web service. Scan a registry image with:

```bash
docker compose -f docker_compose_installations/trivy/compose.yaml run --rm trivy image alpine:3.21
```

To scan files, mount the current directory read-only into the scanner:

```bash
SCAN_PATH="$(pwd)" docker compose -f docker_compose_installations/trivy/compose.yaml run --rm trivy fs /scan
```

Trivy needs network access to download its vulnerability database and any
registry images. Its cache is stored in a Docker volume. The Docker socket is
not mounted, so the image example scans a registry image, not the local Docker
image store.

## Databases and Messaging

Four additional stacks use persistent named volumes and bind their published
ports to localhost. Run the following commands from the repository root.
Choose a supported image tag by setting the corresponding version variable
before the first start; the defaults are PostgreSQL 17, MySQL 8.4, RabbitMQ
4.2 with management, and Kafka 4.1.2. These tags can receive updates. Pin an
exact tested tag for repeatable deployments.

Set passwords without putting them in shell history. Keep them private and
protect access to Docker: users who can inspect containers can see environment
variables. Supply the same variables when running later Compose commands.

### PostgreSQL

```bash
read -r -s -p 'PostgreSQL password: ' POSTGRES_PASSWORD; printf '\n'
export POSTGRES_PASSWORD
docker compose -f docker_compose_installations/postgresql/compose.yaml up -d
docker compose -f docker_compose_installations/postgresql/compose.yaml exec postgresql psql -U app -d app
```

The default user and database are `app`; set `POSTGRES_USER` and `POSTGRES_DB`
before first start to change them. Set `POSTGRES_VERSION` or `POSTGRES_PORT`
to choose a different image tag or host port. Default port: `5432`.

### MySQL

```bash
read -r -s -p 'MySQL root password: ' MYSQL_ROOT_PASSWORD; printf '\n'
read -r -s -p 'MySQL application password: ' MYSQL_PASSWORD; printf '\n'
export MYSQL_ROOT_PASSWORD MYSQL_PASSWORD
docker compose -f docker_compose_installations/mysql/compose.yaml up -d
docker compose -f docker_compose_installations/mysql/compose.yaml exec mysql mysql -u app -p app
```

The default application user and database are `app`; set `MYSQL_USER` and
`MYSQL_DATABASE` before first start to change them. Use a different strong
password for the root and application users. Set `MYSQL_VERSION` or
`MYSQL_PORT` to change the image tag or host port. Default port: `3306`.

### RabbitMQ

```bash
read -r -s -p 'RabbitMQ password: ' RABBITMQ_PASSWORD; printf '\n'
export RABBITMQ_PASSWORD
docker compose -f docker_compose_installations/rabbitmq/compose.yaml up -d
```

The default user is `app`; set `RABBITMQ_USER` before first start to change
it. The management UI is at http://localhost:15672, and AMQP uses port `5672`.
Set `RABBITMQ_VERSION` to a management image tag such as `4.2-management`;
`RABBITMQ_PORT` and `RABBITMQ_MANAGEMENT_PORT` change host ports.

### Kafka

Generate a unique cluster ID once and keep it for the life of this volume:

```bash
export KAFKA_VERSION=4.1.2
KAFKA_CLUSTER_ID="$(docker run --rm --entrypoint /opt/kafka/bin/kafka-storage.sh "apache/kafka:$KAFKA_VERSION" random-uuid)"
export KAFKA_CLUSTER_ID
docker compose -f docker_compose_installations/kafka/compose.yaml up -d
```

Record the cluster ID securely for future Compose commands; do not generate a
new ID for existing data. The broker uses KRaft without ZooKeeper and listens
on `localhost:9092`; set `KAFKA_PORT` before startup to use another host port.
Its internal listener is `kafka:19092` for clients on the Compose network.
This single-node broker uses plaintext without authentication and is for local
development, not a fault-tolerant or production cluster.

```bash
docker compose -f docker_compose_installations/kafka/compose.yaml exec kafka /opt/kafka/bin/kafka-topics.sh --bootstrap-server kafka:19092 --create --topic example
docker compose -f docker_compose_installations/kafka/compose.yaml exec kafka /opt/kafka/bin/kafka-topics.sh --bootstrap-server kafka:19092 --list
```

For all four stacks, initial database users and passwords are only created on
the first start of an empty volume. Changing environment variables later does
not update existing credentials. Back up and follow the product's upgrade
procedure before changing versions: changing an image tag does not migrate
existing data, and downgrades can fail or damage it.

## Manage and Stop

Use the same Compose file and required password variables for management
commands. For example:

```bash
docker compose -f docker_compose_installations/jenkins/compose.yaml ps
docker compose -f docker_compose_installations/jenkins/compose.yaml logs -f
docker compose -f docker_compose_installations/jenkins/compose.yaml down
```

`down` stops and removes containers but keeps named volumes and their data.
Do not use `down -v` unless you intend to delete that stack's stored data.
These stacks are separate from the main menu's host installers and uninstaller.

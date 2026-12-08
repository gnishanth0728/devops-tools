# Databases and Messaging on Ubuntu VMs

These installers set up standalone services directly on an Ubuntu VM, without
Docker. Run `bash install.sh` and choose:

| Option | Service | Version source |
| --- | --- | --- |
| 34 | PostgreSQL | Configured Ubuntu APT repositories |
| 35 | MySQL | Configured Ubuntu APT repositories |
| 36 | RabbitMQ | Configured Ubuntu APT repositories |
| 37 | Kafka | Apache Kafka 4.1+ release downloads |

You can also run the installers directly from the repository root:

```bash
bash postgresql/install_postgresql.sh
bash mysql/install_mysql.sh
bash rabbitmq/install_rabbitmq.sh
bash kafka/install_kafka.sh
```

Run only the commands for the services you want. These options are not part of
**Install all** and are not removed by the repository's uninstaller.

## Before Installation

Use a systemd-based Ubuntu VM with internet and sudo access. The package-based
installers list versions from the VM's configured APT repositories, which may
only offer one version or an older release. They install PostgreSQL's Ubuntu
metapackage, whose version selects the PostgreSQL major version. They refuse
to replace an existing package or data directory. Configure any additional APT
repositories yourself, and check package and dependency compatibility first.

Kafka requires Java 17 or newer, `curl`, `python3`, `tar`, `sha512sum`, and
`ss`. Its installer downloads an Apache release and verifies its SHA-512
checksum. It refuses to overwrite its own existing files or reuse its service
user, and checks that ports 9092 and 9093 are free. If an installation fails
partway through, inspect the reported files and service state before any manual
recovery; do not delete existing data or rerun blindly.

## Use and Security

Check services with:

```bash
systemctl status postgresql
systemctl status mysql
systemctl status rabbitmq-server
systemctl status devops-tools-kafka
```

PostgreSQL and MySQL use their Ubuntu package defaults. For local administrator
access, use `sudo -u postgres psql` or `sudo mysql`, respectively. Create
separate users and databases for applications.

RabbitMQ uses its package defaults. The default `guest` account is restricted to
local connections. Configure dedicated users and permissions before use. The VM
installer does not enable the management plugin or configure its web interface.

Kafka is installed as `devops-tools-kafka` with data in
`/var/lib/devops-tools-kafka/data`. It listens on `localhost:9092`; it has no
authentication or TLS and is intended for local development. For example:

```bash
/opt/devops-tools/kafka/bin/kafka-topics.sh --bootstrap-server localhost:9092 --create --topic example
/opt/devops-tools/kafka/bin/kafka-topics.sh --bootstrap-server localhost:9092 --list
```

This is a single-node Kafka broker, not a fault-tolerant cluster. Before remote
or production use, follow the upstream security and deployment guides, set up
authentication, TLS, backups and monitoring, and restrict firewall and EC2
security-group access. These installers do not modify security groups. RabbitMQ
and package defaults may listen beyond localhost, so check the actual bindings
before connecting the VM to a network.

Database and message data persist across service restarts. Back up data before
upgrading; selecting another version is not a data migration and the
installers do not perform upgrades or removals of existing installations.

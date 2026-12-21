#!/usr/bin/env bash
# Run this script ON the DB VM (172.16.3.10) after connecting through Bastion.
set -Eeuo pipefail
sudo apt-get update
sudo apt-get install -y postgresql postgresql-contrib
sudo systemctl enable --now postgresql

# Configure PostgreSQL to listen on the DB VM private interface.
PG_VERSION="$(psql --version | awk '{print $3}' | cut -d. -f1)"
PG_CONF="/etc/postgresql/${PG_VERSION}/main/postgresql.conf"
PG_HBA="/etc/postgresql/${PG_VERSION}/main/pg_hba.conf"

sudo sed -i "s/^#listen_addresses =.*/listen_addresses = 'localhost,172.16.3.10'/" "$PG_CONF"
# Allow only the App subnet to connect. Use SCRAM password authentication.
echo "host    all    all    172.16.2.0/24    scram-sha-256" | sudo tee -a "$PG_HBA" >/dev/null
sudo systemctl restart postgresql

echo "PostgreSQL installed. Create the database/user and apply application/db/init.sql using a secure secret."
echo "Do not use a password from a checked-in script."

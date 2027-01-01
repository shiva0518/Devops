# Azure 3-Tier Person Management Application

A DevOps portfolio project built from the user's uploaded FastAPI/PostgreSQL source folder and adapted to the supplied Azure hub-and-spoke architecture.

## Application

The primary deployed application is **Person Management v3**:
- FastAPI backend
- PostgreSQL database
- HTML frontend served by Nginx
- Person fields: first name, last name, email, age, gender, phone and ZIP code
- CRUD operations, generated bulk records and bulk delete

The uploaded source folder also included two item CRUD versions. Both are preserved under `application/variants/`.

> This uploaded source is a person/item CRUD application. It is not a document upload application.

## Azure architecture

| Tier | Subnet | Private IP | Service |
|---|---|---|---|
| Web | `172.16.1.0/24` | `172.16.1.10` | Nginx frontend |
| Application | `172.16.2.0/24` | `172.16.2.10` | FastAPI |
| Database | `172.16.3.0/24` | `172.16.3.10` | PostgreSQL TCP 5432 |

Hub/spoke details and reserved hub subnets are in [docs/architecture.md](docs/architecture.md).

## Repository structure

```text
.
├── application/
│   ├── web/                  # Nginx + Person Management frontend
│   ├── app/                  # FastAPI API
│   ├── db/                   # PostgreSQL schema
│   ├── variants/             # Other two uploaded app versions
│   ├── docker-compose.yml    # Local 3-container test
│   └── .env.example
├── infrastructure/
│   ├── scripts/              # Azure CLI network, VM and DB setup
│   └── k8s/                  # Optional sanitized Kubernetes API manifest
├── docs/
└── .github/workflows/
```

## Run locally with Docker Compose

Prerequisites: Docker Desktop or Docker Engine with Compose.

```bash
cd application
cp .env.example .env
```

Edit `.env` and set a strong random `POSTGRES_PASSWORD`. Then:

```bash
docker compose up --build -d
```

Open:
- Frontend: http://localhost:8080
- API docs: http://localhost:8080/docs
- Health check: http://localhost:8080/api/health

Stop containers:

```bash
docker compose down
```

Delete the local database volume (this deletes local test data):

```bash
docker compose down -v
```

## Deploy Azure network

1. Install Azure CLI and authenticate: `az login`.
2. Select the correct subscription: `az account set --subscription "<SUBSCRIPTION_ID>"`.
3. Copy configuration:

```bash
cd infrastructure/scripts
cp 00-config.example.sh 00-config.sh
```

4. Review `00-config.sh`, especially region, CIDRs, VM SKU and ports.
5. Deploy VNets, subnets, NSGs and peering:

```bash
bash 01-network.sh
```

6. Create three Linux VMs with SSH public-key authentication:

```bash
export SSH_PUBLIC_KEY_PATH="$HOME/.ssh/id_ed25519.pub"
bash 02-create-vms.sh
```

7. Configure PostgreSQL on the DB VM after connecting through Bastion:

```bash
bash 04-install-postgres-on-db-vm.sh
```

The database script installs PostgreSQL and allows the App subnet in `pg_hba.conf`. Create the database/user securely and apply `application/db/init.sql`. Never put DB passwords in shell scripts or Git.

## Deploy containers to the three VMs

Build and publish the `web` and `app` images to your Azure Container Registry (ACR), then run them on their respective VMs. Configure:
- Web container `APP_UPSTREAM=172.16.2.10`
- App container `DATABASE_URL` pointing to `172.16.3.10:5432`
- DB container/service private-only on TCP 5432

The supplied Docker Compose file is intended for local end-to-end testing. It puts the database on an internal Docker network and does not publish PostgreSQL to the host.

## Container image publishing and VM deployment

Build and push the separate web/API images to ACR using `infrastructure/scripts/05-build-and-push-acr.sh`. Follow [docs/vm-container-deployment.md](docs/vm-container-deployment.md) to run the Web, API and PostgreSQL tiers on their respective private VMs.

## CI/CD

GitHub Actions currently validates Python syntax and Bash syntax. Add build/push/deploy jobs after creating your ACR and configuring GitHub Actions OIDC with Azure. Do not store long-lived Azure credentials in repository files.

## Security notes

- The uploaded Kubernetes manifest contained a hard-coded PostgreSQL password. That credential is deliberately not carried into the final manifests. If it was ever used in a live environment, rotate it.
- Never commit `.env`, passwords, tokens, private keys or database connection strings.
- Use Key Vault and managed identity or GitHub OIDC for production secret delivery.
- NSGs restrict Web → App to TCP 8000 and App → DB to TCP 5432. Review the effective NSG rules and routes before production.
- The scripts reserve Firewall/Bastion/Gateway/Application Gateway subnets; they do not deploy those services.
- The app source has no authentication/authorization. Do not expose it to public users without adding access controls.

## Source provenance

The application code and frontend variants are taken from the user-uploaded `fastapi-postgres-app-main.zip`. See [docs/source-code-map.md](docs/source-code-map.md).


## DevSecOps additions

The repository now includes a GitHub Actions security workflow:
- Gitleaks secret scanning
- pip-audit dependency checks
- Trivy scans of locally built Web/API container images
- Checkov checks for Kubernetes manifests
- Python syntax validation

See [docs/devsecops-pipeline.md](docs/devsecops-pipeline.md).

## Kubernetes deployment manifests

The `infrastructure/k8s/` directory contains:
- Namespace, API Deployment/Service and Web Deployment/Service
- PostgreSQL StatefulSet with persistent volume claim template
- Kubernetes NetworkPolicy
- Example Secret manifest (placeholder values only)
- Kustomize entry point

Before deploying, create the namespace and secret securely, update the image names/tags, and ensure the cluster network plugin enforces NetworkPolicy. The example PostgreSQL StatefulSet is for learning/demo use, not a production-managed database. For production, use a managed database and external secret integration.

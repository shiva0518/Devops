# Deploy the three containers across the three Azure VMs

This runbook assumes the VMs have Docker Engine installed and can pull images from your Azure Container Registry (ACR). Configure ACR authentication securely on each VM (prefer managed identity with `AcrPull` where supported).

## 1. Build and push images

From the repository root:

```bash
az login
az acr login --name <ACR_NAME>
export ACR_NAME=<ACR_NAME>
export IMAGE_TAG=latest
bash infrastructure/scripts/05-build-and-push-acr.sh
```

## 2. Web VM (172.16.1.10)

Run the Nginx image. It serves the frontend and forwards `/api/` to the App VM:

```bash
docker run -d --name person-web --restart unless-stopped \
  -p 80:80 -e APP_UPSTREAM=172.16.2.10 \
  <ACR_NAME>.azurecr.io/person-web:latest
```

## 3. App VM (172.16.2.10)

Set the DB connection string in the VM's protected environment or retrieve it from Key Vault at runtime. Do not paste it into shell history or a Git-tracked file.

```bash
docker run -d --name person-api --restart unless-stopped \
  -p 8000:8000 \
  -e DATABASE_URL="$DATABASE_URL" \
  <ACR_NAME>.azurecr.io/person-api:latest
```

For a hardened setup, do not publish port 8000 publicly; it is reachable only over the VNet, and the App NSG should allow it only from the Web subnet.

## 4. DB VM (172.16.3.10)

Install PostgreSQL, create `persondb` and `personapp` as described in `application/db/README.md`, and apply `application/db/init.sql`. Ensure the database listens on its private IP and accepts TCP 5432 only from `172.16.2.0/24`.

## 5. Validate

- Browse to the Web VM through Application Gateway (once deployed) or a controlled test path.
- Verify the UI can create, list, update and delete person records.
- Open `/api/health` through the web endpoint.
- Verify Web → DB direct access is denied.
- Verify App → DB TCP 5432 works.
- Verify DB is not exposed to the public internet.

The Azure Firewall, Bastion and Application Gateway resources are reserved in the supplied network layout but are not deployed by the current network script. Deploy and configure them before treating the topology as production-ready.

# DevSecOps pipeline

The `devsecops.yml` workflow adds repeatable security checks:

1. Python syntax validation.
2. Gitleaks secret scanning.
3. pip-audit dependency vulnerability checks.
4. Docker builds for API and Web images.
5. Trivy HIGH/CRITICAL image vulnerability checks (blocking).
6. Checkov Kubernetes manifest checks (currently soft-fail while findings are reviewed).

## Local commands

```bash
# Build local images
docker build -t person-api:local application/app
docker build -t person-web:local application/web

# Scan images (requires Trivy installed)
trivy image --severity HIGH,CRITICAL person-api:local
trivy image --severity HIGH,CRITICAL person-web:local

# Scan IaC (requires Checkov installed)
checkov -d infrastructure/k8s --framework kubernetes

# Scan Git history / working tree (requires Gitleaks installed)
gitleaks detect --source . --verbose
```

The pipeline does not yet publish to ACR or deploy to Azure. Those steps require an ACR and GitHub-to-Azure OIDC configuration. Do not add long-lived Azure credentials to GitHub secrets.

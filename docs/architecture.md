# Azure 3-tier architecture

## Addressing supplied for this project

### Hub
- Resource group: `AZB60-HUB-RG`
- VNet: `AZB60-HUB-RG-vNET1`
- Address space: `10.60.0.0/16`
- JumpServersSubnet: `10.60.1.0/24`
- AzureFirewallSubnet: `10.60.10.0/24`
- AzureBastionSubnet: `10.60.20.0/24`
- GatewaySubnet: `10.60.30.0/24`
- PvtEndpointSubnet: `10.60.40.0/24`
- APIMSubnet: `10.60.50.0/24`

### Spoke
- Resource group: `AZB60-SP1-RG`
- VNet: `AZB60-SP1-RG-vNET1`
- Address space: `172.16.0.0/16`
- WebSubnet: `172.16.1.0/24` — web VM `172.16.1.10`
- AppSubnet: `172.16.2.0/24` — API VM `172.16.2.10`
- DbSubnet: `172.16.3.0/24` — PostgreSQL VM `172.16.3.10`
- AppGatewaySubnet: `172.16.10.0/24` — reserved for Application Gateway

## Request flow

```text
Client
  |
  v
Application Gateway / WAF (planned; dedicated subnet reserved)
  |
  v
Web VM 172.16.1.10 (Nginx + uploaded Person Management HTML)
  | TCP 8000, permitted by App NSG only from Web subnet
  v
App VM 172.16.2.10 (FastAPI + asyncpg)
  | TCP 5432, permitted by DB NSG only from App subnet
  v
DB VM 172.16.3.10 (PostgreSQL)
```

The Web tier does not connect directly to PostgreSQL. The API tier uses the `DATABASE_URL` environment variable to connect to PostgreSQL.

## Hub/spoke and security

The scripts create hub/spoke VNet peering and tier NSGs. NSGs are stateful. Peering alone does not force traffic through Azure Firewall; route tables/UDRs and firewall policy are required for centralized inspection. Firewall, Bastion, VPN Gateway and Application Gateway subnets are reserved by the supplied architecture, but the network script does not deploy those services. Deploy them separately before relying on them.

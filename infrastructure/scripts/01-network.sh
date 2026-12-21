#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="${CONFIG_FILE:-${SCRIPT_DIR}/00-config.sh}"
if [[ ! -f "$CONFIG_FILE" ]]; then
  echo "Missing $CONFIG_FILE. Copy 00-config.example.sh to 00-config.sh and edit it." >&2
  exit 1
fi
# shellcheck source=/dev/null
source "$CONFIG_FILE"

command -v az >/dev/null || { echo "Azure CLI (az) is required." >&2; exit 1; }
az account show >/dev/null 2>&1 || { echo "Run 'az login' and select a subscription first." >&2; exit 1; }

ensure_subnet() {
  local rg="$1" vnet="$2" name="$3" prefix="$4"
  if az network vnet subnet show -g "$rg" --vnet-name "$vnet" -n "$name" >/dev/null 2>&1; then
    echo "Subnet exists: $name (not changing its address prefix)"
  else
    az network vnet subnet create -g "$rg" --vnet-name "$vnet" -n "$name" \
      --address-prefixes "$prefix" >/dev/null
    echo "Created subnet: $name"
  fi
}

ensure_nsg() {
  local rg="$1" name="$2"
  az network nsg show -g "$rg" -n "$name" >/dev/null 2>&1 ||
    az network nsg create -g "$rg" -n "$name" --location "$LOCATION" >/dev/null
}

ensure_rule() {
  local rg="$1" nsg="$2" name="$3" priority="$4" source="$5" port="$6" description="$7"
  if az network nsg rule show -g "$rg" --nsg-name "$nsg" -n "$name" >/dev/null 2>&1; then
    az network nsg rule update -g "$rg" --nsg-name "$nsg" -n "$name" \
      --priority "$priority" --direction Inbound --access Allow --protocol Tcp \
      --source-address-prefixes "$source" --source-port-ranges '*' \
      --destination-address-prefixes '*' --destination-port-ranges "$port" \
      --description "$description" >/dev/null
  else
    az network nsg rule create -g "$rg" --nsg-name "$nsg" -n "$name" \
      --priority "$priority" --direction Inbound --access Allow --protocol Tcp \
      --source-address-prefixes "$source" --source-port-ranges '*' \
      --destination-address-prefixes '*' --destination-port-ranges "$port" \
      --description "$description" >/dev/null
  fi
}

ensure_association() {
  local rg="$1" vnet="$2" subnet="$3" nsg="$4"
  az network vnet subnet update -g "$rg" --vnet-name "$vnet" -n "$subnet" \
    --network-security-group "$nsg" >/dev/null
}

echo "Creating resource groups..."
az group create --location "$LOCATION" -n "$HUB_RG" >/dev/null
az group create --location "$LOCATION" -n "$SPOKE_RG" >/dev/null

echo "Creating hub VNet and subnets..."
az network vnet create -g "$HUB_RG" -n "$HUB_VNET" --address-prefixes "$HUB_VNET_CIDR" \
  --subnet-name JumpServersSubnet --subnet-prefixes "$HUB_JUMP_SUBNET_CIDR" \
  --location "$LOCATION" >/dev/null

ensure_subnet "$HUB_RG" "$HUB_VNET" AzureFirewallSubnet "$HUB_FIREWALL_SUBNET_CIDR"
ensure_subnet "$HUB_RG" "$HUB_VNET" AzureBastionSubnet "$HUB_BASTION_SUBNET_CIDR"
ensure_subnet "$HUB_RG" "$HUB_VNET" GatewaySubnet "$HUB_GATEWAY_SUBNET_CIDR"
ensure_subnet "$HUB_RG" "$HUB_VNET" PvtEndpointSubnet "$HUB_PRIVATE_ENDPOINT_SUBNET_CIDR"
ensure_subnet "$HUB_RG" "$HUB_VNET" APIMSubnet "$HUB_APIM_SUBNET_CIDR"

echo "Creating spoke VNet and three tier subnets..."
az network vnet create -g "$SPOKE_RG" -n "$SPOKE_VNET" --address-prefixes "$SPOKE_VNET_CIDR" \
  --subnet-name "$WEB_SUBNET" --subnet-prefixes "$WEB_SUBNET_CIDR" \
  --location "$LOCATION" >/dev/null

ensure_subnet "$SPOKE_RG" "$SPOKE_VNET" "$APP_SUBNET" "$APP_SUBNET_CIDR"
ensure_subnet "$SPOKE_RG" "$SPOKE_VNET" "$DB_SUBNET" "$DB_SUBNET_CIDR"
ensure_subnet "$SPOKE_RG" "$SPOKE_VNET" "$APPGW_SUBNET" "$APPGW_SUBNET_CIDR"

echo "Creating tier NSGs..."
WEB_NSG="${SPOKE_RG}-WEB-NSG"
APP_NSG="${SPOKE_RG}-APP-NSG"
DB_NSG="${SPOKE_RG}-DB-NSG"
az network nsg create -g "$SPOKE_RG" -n "$WEB_NSG" --location "$LOCATION" >/dev/null 2>&1 || true
az network nsg create -g "$SPOKE_RG" -n "$APP_NSG" --location "$LOCATION" >/dev/null 2>&1 || true
az network nsg create -g "$SPOKE_RG" -n "$DB_NSG" --location "$LOCATION" >/dev/null 2>&1 || true

# Admin access: Bastion subnet only. No public SSH rule is created.
ensure_rule "$SPOKE_RG" "$WEB_NSG" Allow-SSH-From-Bastion 100 "$HUB_BASTION_SUBNET_CIDR" 22 "SSH from Azure Bastion subnet only"
ensure_rule "$SPOKE_RG" "$APP_NSG" Allow-SSH-From-Bastion 100 "$HUB_BASTION_SUBNET_CIDR" 22 "SSH from Azure Bastion subnet only"
ensure_rule "$SPOKE_RG" "$DB_NSG" Allow-SSH-From-Bastion 100 "$HUB_BASTION_SUBNET_CIDR" 22 "SSH from Azure Bastion subnet only"

# Web ingress from the reserved Application Gateway subnet only.
ensure_rule "$SPOKE_RG" "$WEB_NSG" Allow-Web-HTTP-From-AppGW 110 "$APPGW_SUBNET_CIDR" "$WEB_HTTP_PORT" "HTTP from Application Gateway subnet"
ensure_rule "$SPOKE_RG" "$WEB_NSG" Allow-Web-HTTPS-From-AppGW 111 "$APPGW_SUBNET_CIDR" "$WEB_HTTPS_PORT" "HTTPS from Application Gateway subnet"

# East-west application flows are restricted to the immediately preceding tier.
ensure_rule "$SPOKE_RG" "$APP_NSG" Allow-App-From-Web 110 "$WEB_SUBNET_CIDR" "$APP_PORT" "Application port from Web tier only"
ensure_rule "$SPOKE_RG" "$DB_NSG" Allow-DB-From-App 110 "$APP_SUBNET_CIDR" "$DB_PORT" "Database port from Application tier only"

echo "Associating NSGs with tier subnets..."
ensure_association "$SPOKE_RG" "$SPOKE_VNET" "$WEB_SUBNET" "$WEB_NSG"
ensure_association "$SPOKE_RG" "$SPOKE_VNET" "$APP_SUBNET" "$APP_NSG"
ensure_association "$SPOKE_RG" "$SPOKE_VNET" "$DB_SUBNET" "$DB_NSG"

echo "Creating bidirectional hub-spoke peering..."
HUB_ID="$(az network vnet show -g "$HUB_RG" -n "$HUB_VNET" --query id -o tsv)"
SPOKE_ID="$(az network vnet show -g "$SPOKE_RG" -n "$SPOKE_VNET" --query id -o tsv)"

if ! az network vnet peering show -g "$HUB_RG" --vnet-name "$HUB_VNET" -n HubToSpoke >/dev/null 2>&1; then
  az network vnet peering create -g "$HUB_RG" --vnet-name "$HUB_VNET" -n HubToSpoke \
    --remote-vnet "$SPOKE_ID" --allow-vnet-access >/dev/null
fi
if ! az network vnet peering show -g "$SPOKE_RG" --vnet-name "$SPOKE_VNET" -n SpokeToHub >/dev/null 2>&1; then
  az network vnet peering create -g "$SPOKE_RG" --vnet-name "$SPOKE_VNET" -n SpokeToHub \
    --remote-vnet "$HUB_ID" --allow-vnet-access >/dev/null
fi

echo "Network deployment completed."
echo "NOTE: Peering alone does not force traffic through Azure Firewall. Configure Firewall + UDRs separately."
echo "NOTE: App Gateway subnet is reserved; deploy and configure Application Gateway before expecting user HTTP/HTTPS traffic."

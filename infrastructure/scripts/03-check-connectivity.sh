#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="${CONFIG_FILE:-${SCRIPT_DIR}/00-config.sh}"
[[ -f "$CONFIG_FILE" ]] || { echo "Missing config file: $CONFIG_FILE" >&2; exit 1; }
# shellcheck source=/dev/null
source "$CONFIG_FILE"

echo "Hub VNet:"
az network vnet show -g "$HUB_RG" -n "$HUB_VNET" --query '{name:name,addressSpace:addressSpace.addressPrefixes}' -o jsonc
echo "Spoke VNet:"
az network vnet show -g "$SPOKE_RG" -n "$SPOKE_VNET" --query '{name:name,addressSpace:addressSpace.addressPrefixes}' -o jsonc

echo "Hub peerings:"
az network vnet peering list -g "$HUB_RG" --vnet-name "$HUB_VNET" -o table
echo "Spoke peerings:"
az network vnet peering list -g "$SPOKE_RG" --vnet-name "$SPOKE_VNET" -o table

echo "Tier subnet NSG associations:"
for subnet in "$WEB_SUBNET" "$APP_SUBNET" "$DB_SUBNET"; do
  az network vnet subnet show -g "$SPOKE_RG" --vnet-name "$SPOKE_VNET" -n "$subnet" \
    --query '{subnet:name,prefix:addressPrefix,nsg:networkSecurityGroup.id}' -o jsonc
done

echo "Custom NSG rules:"
for nsg in "${SPOKE_RG}-WEB-NSG" "${SPOKE_RG}-APP-NSG" "${SPOKE_RG}-DB-NSG"; do
  az network nsg rule list -g "$SPOKE_RG" --nsg-name "$nsg" -o table
done

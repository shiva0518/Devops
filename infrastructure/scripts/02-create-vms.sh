#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="${CONFIG_FILE:-${SCRIPT_DIR}/00-config.sh}"
[[ -f "$CONFIG_FILE" ]] || { echo "Missing config file: $CONFIG_FILE" >&2; exit 1; }
# shellcheck source=/dev/null
source "$CONFIG_FILE"

: "${SSH_PUBLIC_KEY_PATH:?Set SSH_PUBLIC_KEY_PATH to the path of your SSH public key, e.g. ~/.ssh/id_ed25519.pub}"
SSH_PUBLIC_KEY_PATH="${SSH_PUBLIC_KEY_PATH/#\~/$HOME}"
[[ -f "$SSH_PUBLIC_KEY_PATH" ]] || { echo "SSH public key not found: $SSH_PUBLIC_KEY_PATH" >&2; exit 1; }
az account show >/dev/null 2>&1 || { echo "Run az login first." >&2; exit 1; }

create_vm() {
  local name="$1" subnet="$2" ip="$3"
  if az vm show -g "$SPOKE_RG" -n "$name" >/dev/null 2>&1; then
    echo "VM already exists: $name (skipping)"
    return
  fi
  az vm create -g "$SPOKE_RG" -n "$name" --location "$LOCATION" \
    --image "$VM_IMAGE" --size "$VM_SIZE" --vnet-name "$SPOKE_VNET" \
    --subnet "$subnet" --private-ip-address "$ip" \
    --admin-username "$ADMIN_USERNAME" --ssh-key-values "$SSH_PUBLIC_KEY_PATH" \
    --public-ip-address "" --os-disk-delete-option Delete --nic-delete-option Delete \
    --security-type Standard >/dev/null
  echo "Created $name at $ip"
}

create_vm "SP1-WEB-VM1" "$WEB_SUBNET" "172.16.1.10"
create_vm "SP1-APP-VM1" "$APP_SUBNET" "172.16.2.10"
create_vm "SP1-DB-VM1" "$DB_SUBNET" "172.16.3.10"

echo "VM creation completed. Connect through Azure Bastion; no VM public IPs were requested."
echo "Confirm the VM SKU is available in $LOCATION and your subscription quota is sufficient."

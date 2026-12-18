#!/usr/bin/env bash
# Écrit inventory/hosts.yml à partir de la sortie public_ip d'un environnement Terraform.
# Nouvelle version : la VM appartient aux groupes db et app.
# Pour la VM du TP2 seulement : une autre cible s'écrit à la main (voir le README).
# À lancer depuis le dossier tp3, après chaque redéploiement : l'IP change.
# Usage : bash scripts/generer-inventaire.sh [dossier de l'environnement] [nom de l'hôte]
set -euo pipefail

ENV_DIR="${1:-../tp2/envs/dev}"
HOTE="${2:-vm-tp2-g1}"

IP=$(terraform -chdir="$ENV_DIR" output -raw public_ip)

mkdir -p inventory
cat > inventory/hosts.yml <<FIN
all:
  vars:
    ansible_ssh_common_args: "-o StrictHostKeyChecking=accept-new"
  hosts:
    ${HOTE}:
      ansible_host: ${IP}
      ansible_user: azureuser
  children:
    db:
      hosts:
        ${HOTE}:
    app:
      hosts:
        ${HOTE}:
FIN

echo "Inventaire écrit : ${HOTE} -> ${IP}"

#!/usr/bin/env bash
# Crée ou met à jour un environnement avec Terraform, puis le configure avec Ansible.
# Avec l'argument local, saute Terraform et l'inventaire : la machine est déjà
# décrite dans inventory/hosts.yml (VM locale, serveur sur site ou WSL).
# À lancer depuis le dossier tp3 : bash scripts/deployer.sh [dev|test|local]
set -euo pipefail

ENV="${1:-dev}"
ENV_DIR="../tp2/envs/${ENV}"

echo "== Terraform : environnement ${ENV}"
# À compléter : init, puis apply sans question interactive
# (à sauter, comme l'inventaire, quand ENV vaut local)


echo "== Inventaire"
# À compléter : régénérer inventory/hosts.yml pour cet environnement


echo "== Attente de la connexion SSH"
# À compléter : attendre que la VM réponde en SSH avant de lancer le playbook
# (indice : module ansible.builtin.wait_for_connection)


echo "== Ansible"
# À compléter : installer les collections, puis lancer le playbook


# TP3, partie 2 : rôles, Ansible Vault et déploiement

Séance 5.

## Objectif

Réorganiser le playbook de la séance 4 en trois rôles (`common`, `postgres`, `app`), chiffrer le mot de passe de la base avec Ansible Vault, ajouter un tableau de bord Streamlit alimenté par PostgreSQL, puis recréer tout l'environnement dev avec une seule commande.

## Déroulement

| Étape | Contenu |
| --- | --- |
| 1. Créer les rôles | `ansible-galaxy`, `requirements.yml`, inventaire |
| 2. Déplacer le code | `common` et `postgres`, puis `changed=0` |
| 3. Chiffrer le mot de passe | `vars.yml`, `vault.yml` et `ansible.cfg` |
| 4. Le rôle app | Environnement Python, Streamlit, service systemd |
| 5. Données et tableau de bord | Table, données d'exemple, tunnel SSH |
| 6. Tout redéployer | `destroy`, script unique, puis `changed=0` |

## Fichiers fournis

| Élément | Contenu | À faire |
| --- | --- | --- |
| `requirements.yml` | Collections Ansible nécessaires | Le copier dans `tp3` |
| `inventory/hosts.yml` | Exemple d'inventaire : une VM dans les groupes `db` et `app` | À relire |
| `scripts/generer-inventaire.sh` | Nouvelle version, avec les groupes `db` et `app` | Remplacer l'ancienne version |
| `scripts/deployer.sh` | Squelette du script de déploiement | Le compléter (étape 6) |
| `fichiers-fournis/app.py` | Tableau de bord Streamlit | Le placer dans `roles/app/files/` |
| `fichiers-fournis/mesures.csv` | Données d'exemple fictives | Les placer dans `roles/postgres/files/` |

On continue dans le dossier `tp3` de la séance 4 :

```bash
cd ~/<depot-du-groupe>/tp3
cp ~/IaC-course/tp3/partie2/requirements.yml .
cp ~/IaC-course/tp3/partie2/scripts/*.sh scripts/
```

## Point de départ

Redéployez dev, régénérez l'inventaire et relancez le playbook de la séance 4 :

```bash
terraform -chdir=../tp2/envs/dev apply
bash scripts/generer-inventaire.sh
ansible-playbook site.yml
```

## Étape 1 : créer les rôles

```bash
ansible-galaxy role init roles/common
ansible-galaxy role init roles/postgres
ansible-galaxy role init roles/app
ansible-galaxy collection install -r requirements.yml
```

L'inventaire place maintenant la VM dans deux groupes, `db` et `app` (voir `inventory/hosts.yml`).

Arborescence cible :

```text
tp3/
├── ansible.cfg
├── requirements.yml
├── site.yml
├── inventory/
│   ├── hosts.yml
│   └── group_vars/all/
├── roles/
│   ├── common/
│   ├── postgres/
│   └── app/
├── files/cles/
└── scripts/
```

## Étape 2 : déplacer le code dans les rôles

| Dans le playbook de la séance 4 | Dans les rôles |
| --- | --- |
| Tâches du premier play | `roles/common/tasks/main.yml` |
| Tâches du second play | `roles/postgres/tasks/main.yml` |
| Handler `Redémarrer PostgreSQL` | `roles/postgres/handlers/main.yml` |
| `templates/tp3.conf.j2` | `roles/postgres/templates/` |
| `base_packages`, `admins` | `common_packages`, `common_admins` |
| `pg_max_connections`, `pg_app_db`... | `postgres_max_connections`... |

- Les variables sont préfixées par le nom du rôle.
- Les valeurs par défaut vont dans `defaults/main.yml` du rôle ; les valeurs propres au groupe restent dans l'inventaire, dans `inventory/group_vars/all/`.
- `site.yml` applique `common` sur tous les hôtes, `postgres` sur le groupe `db` et `app` sur le groupe `app`.

Résultat attendu :

```bash
ansible-playbook site.yml
```

```text
PLAY RECAP ****************
vm-tp2-g1 : ok=16 changed=0
```

La réorganisation ne change rien sur la machine. Sinon, `--check --diff` montre la différence.

## Étape 3 : chiffrer le mot de passe

Le mot de passe de la base passe dans `inventory/group_vars/all/vault.yml`, chiffré. Les autres variables du groupe vont dans `inventory/group_vars/all/vars.yml`, qui renvoie vers la variable chiffrée. Par convention, les variables du fichier chiffré commencent par `vault_` :

```yaml
# vars.yml
postgres_db_password: "{{ vault_db_password }}"

# vault.yml, avant chiffrement
vault_db_password: "<mot de passe choisi par le groupe>"
```

Puis, dans le dossier `tp3` :

```bash
# 1. Le mot de passe de Vault, hors du dépôt
read -rsp "Mot de passe Vault : " P; echo "$P" > ~/.vault_pass_tp3; unset P
chmod 600 ~/.vault_pass_tp3

# 2. Chiffrer, vérifier, relancer
ansible-vault encrypt inventory/group_vars/all/vault.yml
ansible-vault view inventory/group_vars/all/vault.yml
ansible-playbook site.yml           # changed=0
```

Ajouter à `ansible.cfg`, dans la section `[defaults]` :

```ini
vault_password_file = ~/.vault_pass_tp3
```

Ajouter à `.gitignore` :

```text
# Mot de passe de Vault
.vault_pass*
```

Un seul mot de passe de Vault par groupe, partagé par un autre canal que le dépôt. Sans lui, personne ne peut lancer le playbook.

## Étape 4 : le rôle app

Tâches à écrire dans `roles/app/tasks/main.yml` : un compte système pour l'application, son dossier, un environnement Python avec Streamlit, le code (`app.py` fourni), un fichier d'environnement avec les paramètres de connexion, une unité systemd, puis le service démarré et activé.

Extrait :

```yaml
- name: Environnement Python de l'application
  ansible.builtin.pip:
    name: "{{ app_python_packages }}"
    virtualenv: "{{ app_dir }}/venv"
    virtualenv_command: python3 -m venv
  notify: Redémarrer l'application

- name: Paramètres de connexion à la base
  ansible.builtin.template:
    src: app.env.j2
    dest: "{{ app_env_file }}"
    mode: "0600"
  diff: false
  notify: Redémarrer l'application

- name: Application démarrée et activée
  ansible.builtin.systemd_service:
    name: "{{ app_service }}"
    state: started
    enabled: true
    daemon_reload: true
```

Extrait du modèle d'unité systemd, `roles/app/templates/tp3-app.service.j2` :

```ini
[Service]
User={{ app_user }}
EnvironmentFile={{ app_env_file }}
ExecStart={{ app_dir }}/venv/bin/streamlit \
  run app.py --server.address 127.0.0.1
```

À retenir :

- `app_python_packages` : versions figées dans `defaults`, par exemple `streamlit==1.67.0` et `psycopg[binary]==3.3.8` ;
- `127.0.0.1` : l'application n'écoute que sur la VM ;
- `diff: false` : le mot de passe n'apparaît pas dans le diff ;
- l'application lit `PGHOST`, `PGDATABASE`, `PGUSER` et `PGPASSWORD` dans son fichier d'environnement.

## Étape 5 : données et tableau de bord

Dans le rôle `postgres`, un fichier de tâches `donnees.yml` copie `mesures.csv` sur la VM, crée la table `mesures` (colonnes `jour date`, `ville text`, `temperature numeric(4,1)`), puis charge les données une seule fois.

Extrait de `roles/postgres/tasks/donnees.yml` :

```yaml
- name: Nombre de mesures déjà chargées
  community.postgresql.postgresql_query:
    login_db: "{{ postgres_db_name }}"
    query: SELECT count(*) AS n FROM mesures
  become: true
  become_user: postgres
  register: postgres_mesures
  changed_when: false

- name: Mesures chargées dans la table
  community.postgresql.postgresql_copy:
    login_db: "{{ postgres_db_name }}"
    copy_from: "{{ postgres_data_file }}"
    dst: mesures
    options: {format: csv, header: true}
  become: true
  become_user: postgres
  when: postgres_mesures.query_result[0].n == 0
```

Pour ouvrir le tableau de bord dans le navigateur du poste, passer par un tunnel SSH :

```bash
ssh -L 8501:localhost:8501 azureuser@<ip>
# puis http://localhost:8501
```

## Étape 6 : tout redéployer

Complétez `scripts/deployer.sh` : Terraform, inventaire, attente de SSH, puis les trois rôles. Ensuite :

1. `terraform -chdir=../tp2/envs/dev destroy` : la VM disparaît, le stockage de l'état reste.
2. `bash scripts/deployer.sh dev` : tout est recréé.
3. Ouvrir le tunnel, puis le tableau de bord. Aucune action manuelle sur la VM.
4. `bash scripts/deployer.sh dev` à nouveau : Terraform affiche `No changes`, Ansible `changed=0`.
5. En fin de séance : `terraform destroy`, en gardant le compte de stockage de l'état.

Question : le script applique le plan de Terraform sans demander de confirmation. Pourquoi est-ce acceptable en dev, et pas en production ?

## Captures à garder

- Le `PLAY RECAP` à `changed=0` après la réorganisation.
- Le fichier `vault.yml` tel qu'il apparaît dans Git.
- Le tableau de bord, ouvert par le tunnel SSH.
- Le `PLAY RECAP` du redéploiement complet.

## Question de réflexion

`deployer.sh` tourne sur votre poste, avec vos droits Azure et votre mot de passe Vault. Que faut-il pour le faire tourner dans GitHub Actions, sans aucun secret en clair ?

## Pour la séance 6

- Pousser `tp3` : `vault.yml` chiffré, jamais le fichier `.vault_pass`.
- Créer le dépôt du projet, y inviter tous les membres, y ranger le code des TP, puis déployer dev avec `deployer.sh`.
- Créer l'identité Azure du pipeline, en suivant les commandes des diapositives de la séance 5.
- Détruire dev une fois le déploiement vérifié.

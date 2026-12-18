# TP3, partie 2 : rôles, Ansible Vault et déploiement

Séance 5.

## Objectif

Réorganiser le playbook de la séance 4 en trois rôles (`common`, `postgres`, `app`), chiffrer le mot de passe de la base avec Ansible Vault, ajouter un tableau de bord Streamlit alimenté par PostgreSQL, puis tout reconstruire avec une seule commande.

Le TP se fait sur la cible choisie en séance 4 : VM du TP2, VM locale ou serveur sur site, ou WSL en dernier recours. Seuls le point de départ, le tunnel de l'étape 5 et l'étape 6 changent d'une cible à l'autre.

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
| `inventory/hosts.yml` | Exemple d'inventaire : une machine dans les groupes `db` et `app` | À relire |
| `scripts/generer-inventaire.sh` | Nouvelle version, avec les groupes `db` et `app` | VM du TP2 : remplacer l'ancienne version |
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

Retrouvez la cible de la séance 4, configurée par le playbook de la séance 4.

VM du TP2 : redéployez dev, régénérez l'inventaire avec la nouvelle version du script, puis relancez le playbook.

```bash
terraform -chdir=../tp2/envs/dev apply
bash scripts/generer-inventaire.sh
ansible-playbook site.yml
```

VM locale, serveur sur site ou WSL : ajoutez le groupe `app` à votre `inventory/hosts.yml`, avec la même machine que dans `db`, puis relancez le playbook (`-K --skip-tags pare-feu` sur WSL seul) :

```yaml
  children:
    db:
      hosts:
        vm-locale:
          ansible_host: 192.168.1.50
          ansible_user: mehdi
    app:
      hosts:
        vm-locale:
```

## Étape 1 : créer les rôles

```bash
ansible-galaxy role init roles/common
ansible-galaxy role init roles/postgres
ansible-galaxy role init roles/app
ansible-galaxy collection install -r requirements.yml
```

L'inventaire place maintenant la machine dans deux groupes, `db` et `app` (voir `inventory/hosts.yml`).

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
- Les deux tâches du pare-feu gardent leur étiquette `pare-feu` dans `roles/common/tasks/main.yml` : sur WSL seul, on continue de les sauter.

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
app_db_password: "{{ postgres_db_password }}"   # transmis au rôle app (étape 4)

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

Le nom de la base et l'utilisateur sont eux aussi définis une seule fois dans `vars.yml`, puis transmis au rôle `app` de la même façon.

Supprimez ensuite `inventory/group_vars/all.yml` et `inventory/group_vars/db.yml` de la séance 4 : leurs variables sont passées dans les rôles et dans `group_vars/all/`, et `db.yml` contient encore le mot de passe en clair.

## Étape 4 : le rôle app

Tâches à écrire dans `roles/app/tasks/main.yml` : le paquet `python3-venv` (sans lui, `python3 -m venv` échoue sur Ubuntu 24.04), un compte système pour l'application, son dossier, un environnement Python avec Streamlit, le code (`app.py` fourni), un fichier d'environnement avec les paramètres de connexion, une unité systemd, puis le service démarré et activé.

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

À écrire aussi :

- le handler `Redémarrer l'application`, dans `roles/app/handlers/main.yml`, notifié par les tâches qui modifient l'application ;
- le modèle `roles/app/templates/app.env.j2`, avec les quatre variables `PGHOST`, `PGDATABASE`, `PGUSER` et `PGPASSWORD` ;
- les valeurs par défaut du rôle (`app_user`, `app_dir`, `app_env_file`, `app_service`, `app_python_packages`...).

Extrait du modèle d'unité systemd, `roles/app/templates/tp3-app.service.j2` :

```ini
[Service]
User={{ app_user }}
EnvironmentFile={{ app_env_file }}
ExecStart={{ app_dir }}/venv/bin/streamlit \
  run app.py --server.address 127.0.0.1
```

L'unité complète a aussi une section `[Unit]` (description, `After=postgresql.service`) et une section `[Install]` avec `WantedBy=multi-user.target` : sans elle, `enabled: true` échoue.

À retenir :

- `app_python_packages` : versions figées dans `defaults`, par exemple `streamlit==1.67.0` et `psycopg[binary]==3.3.8` ;
- `127.0.0.1` : l'application n'écoute que sur la machine elle-même ;
- `diff: false` : le mot de passe n'apparaît pas dans le diff ;
- l'application lit `PGHOST`, `PGDATABASE`, `PGUSER` et `PGPASSWORD` dans son fichier d'environnement.

## Étape 5 : données et tableau de bord

Dans le rôle `postgres`, un fichier de tâches `donnees.yml` copie `mesures.csv` sur la VM, crée la table `mesures` (colonnes `jour date`, `ville text`, `temperature numeric(4,1)`), puis charge les données une seule fois. Le propriétaire de la table est l'utilisateur de l'application (`owner: "{{ postgres_db_user }}"`) : sinon, le tableau de bord n'a pas le droit de la lire.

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

Un rôle n'exécute que son fichier `tasks/main.yml` : importez `donnees.yml` à la fin de `roles/postgres/tasks/main.yml`.

```yaml
- name: Données d'exemple
  ansible.builtin.import_tasks: donnees.yml
  tags: donnees
```

Pour ouvrir le tableau de bord dans le navigateur du poste, passer par un tunnel SSH, avec le compte de connexion de l'inventaire :

```bash
ssh -L 8501:localhost:8501 azureuser@<ip>    # VM du TP2 ; <compte>@<ip> pour une VM locale
# puis http://localhost:8501
```

Sur WSL seul, pas de tunnel : `http://localhost:8501` s'ouvre directement dans le navigateur de Windows.

## Étape 6 : tout redéployer

Complétez `scripts/deployer.sh` : Terraform, inventaire, attente de SSH, puis les trois rôles. Avec l'argument `local`, le script saute Terraform et l'inventaire, et configure la machine déjà décrite dans `inventory/hosts.yml`.

VM du TP2 :

1. `terraform -chdir=../tp2/envs/dev destroy` : la VM disparaît, le stockage de l'état reste.
2. `bash scripts/deployer.sh dev` : tout est recréé.
3. Ouvrir le tunnel, puis le tableau de bord. Aucune action manuelle sur la VM.
4. `bash scripts/deployer.sh dev` à nouveau : Terraform affiche `No changes`, Ansible `changed=0`.
5. En fin de séance : `terraform destroy`, en gardant le stockage de l'état.

VM locale ou serveur sur site : Terraform ne recrée pas cette machine. Si vous avez un instantané de la machine pris avant tout playbook (Ubuntu installé, clé copiée, sudo réglé), restaurez-le, puis lancez `bash scripts/deployer.sh local` : tout est reconfiguré. Sinon, lancez le script deux fois et vérifiez `changed=0` à la seconde exécution. Sur WSL seul, ajoutez `-K --skip-tags pare-feu` à la commande `ansible-playbook` du script.

Question : le script applique le plan de Terraform sans demander de confirmation. Pourquoi est-ce acceptable en dev, et pas en production ?

## Captures à garder

- Le `PLAY RECAP` à `changed=0` après la réorganisation.
- Le fichier `vault.yml` tel qu'il apparaît dans Git.
- Le tableau de bord, ouvert par le tunnel SSH.
- Le `PLAY RECAP` du redéploiement complet.

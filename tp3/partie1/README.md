# TP3, partie 1 : configurer les VM avec Ansible

Séance 4.

## Objectif

Configurer la VM de l'environnement dev avec Ansible (comptes de l'équipe, pare-feu, PostgreSQL), puis montrer que le playbook est idempotent.

## Déroulement

| Étape | Contenu |
| --- | --- |
| 1. Construire l'inventaire | Sortie `public_ip`, `ansible.cfg`, premier ping |
| 2. Commandes ad hoc | Facts, commande simple, paquet installé deux fois |
| 3. Organiser les variables | `group_vars` all et db, clés SSH de l'équipe |
| 4. Configuration de base | Paquets, comptes, sudo, pare-feu |
| 5. PostgreSQL | Modèle, handler, base et utilisateur |
| 6. Vérifier et relancer | `--check --diff`, puis `changed=0` |

## Fichiers fournis

| Élément | Contenu | À faire |
| --- | --- | --- |
| `ansible.cfg` | Configuration d'Ansible pour le dossier | Rien, à relire |
| `scripts/generer-inventaire.sh` | Écrit `inventory/hosts.yml` depuis la sortie Terraform | Le lancer après chaque déploiement |
| `inventory/group_vars/all.yml` | Paquets de base et membres du groupe | Mettre les prénoms des membres |
| `inventory/group_vars/db.yml` | Paramètres de PostgreSQL | Rien |
| `site.yml` | Les deux plays, en partie écrits | Compléter les tâches et le handler |
| `templates/tp3.conf.j2` | Modèle de configuration de PostgreSQL | Le compléter |
| `.gitignore` | Seules les clés publiques vont dans le dépôt | Rien |

## Avant de commencer

- Travaillez dans le dossier personnel de WSL (`~/`), pas sous `/mnt/c` : Ansible ignore un `ansible.cfg` placé dans un dossier modifiable par tous.
- Redéployez l'environnement dev de la séance 3 :

  ```bash
  terraform -chdir=~/<depot-du-groupe>/tp2/envs/dev apply
  ```

- Copiez les fichiers fournis dans un dossier `tp3`, à côté de `tp2` :

  ```bash
  cp -r ~/IaC-course/tp3/partie1 ~/<depot-du-groupe>/tp3
  cd ~/<depot-du-groupe>/tp3
  ```

- Installez les collections utilisées par le playbook, si elles manquent :

  ```bash
  ansible-galaxy collection install ansible.posix community.general community.postgresql
  ```

## Étape 1 : construire l'inventaire

```bash
bash scripts/generer-inventaire.sh
ansible-inventory --graph
ansible all -m ansible.builtin.ping
```

Le script lit l'IP de la VM avec `terraform output -raw public_ip` et écrit `inventory/hosts.yml`, avec la VM dans le groupe `db`. Il accepte deux arguments facultatifs : le dossier de l'environnement (`../tp2/envs/dev` par défaut) et le nom de l'hôte (`vm-tp2-g1` par défaut, à adapter au numéro du groupe).

Résultat attendu : `"ping": "pong"`.

Le script est à relancer après chaque redéploiement, puisque l'IP change. Si SSH refuse la connexion à cause d'une clé d'hôte qui a changé, supprimer l'ancienne entrée avec `ssh-keygen -R <ip>`.

## Étape 2 : commandes ad hoc

Depuis le dossier `tp3` :

```bash
# 1. Mémoire de la VM, lue dans les facts
ansible all -m ansible.builtin.setup -a "filter=ansible_memtotal_mb"

# 2. Une commande simple
ansible all -a "uptime"

# 3. Installer htop, deux fois de suite
ansible all -b -m ansible.builtin.apt -a "name=htop update_cache=true"
ansible all -b -m ansible.builtin.apt -a "name=htop"
```

Notez, pour chaque commande, le statut affiché : `SUCCESS` ou `CHANGED`.

Question : la commande `uptime` affiche `CHANGED` alors qu'elle ne modifie rien. Pourquoi ? Et pourquoi la deuxième commande `apt` affiche-t-elle `SUCCESS` ?

## Étape 3 : organiser les variables

Arborescence du dossier `tp3` :

```text
tp3/
├── ansible.cfg
├── site.yml
├── inventory/
│   ├── hosts.yml
│   └── group_vars/
│       ├── all.yml
│       └── db.yml
├── templates/
│   └── tp3.conf.j2
├── scripts/
│   └── generer-inventaire.sh
└── files/cles/
    ├── amina.pub
    └── karim.pub
```

1. Dans `group_vars/all.yml`, remplacez la liste `admins` par les prénoms des membres du groupe.
2. Chaque membre dépose sa clé publique dans `files/cles/<nom>.pub` :

   ```bash
   mkdir -p files/cles
   ssh-keygen -t ed25519            # seulement si vous n'avez pas encore de clé
   cp ~/.ssh/id_ed25519.pub files/cles/<nom>.pub
   ```

À noter :

- `acl` est nécessaire pour agir avec le compte `postgres`.
- Le mot de passe en clair dans `db.yml` est provisoire : il sera chiffré avec Ansible Vault en séance 5.

## Étape 4 : configuration de base

Le premier play de `site.yml`, dans l'ordre :

1. Paquets de base
2. Groupe `admins`
3. Un compte par membre
4. Clé SSH de chaque membre
5. `sudo` sans mot de passe
6. SSH autorisé, puis pare-feu actif

Les tâches 4 à 6 sont fournies. Écrivez les tâches 1 à 3, avec les modules `ansible.builtin.apt`, `ansible.builtin.group` et `ansible.builtin.user`.

Autoriser SSH avant d'activer le pare-feu : dans l'ordre inverse, Ansible perd sa connexion à la VM.

## Étape 5 : PostgreSQL

Le second play installe PostgreSQL et crée l'utilisateur et la base de l'application. À compléter :

- `templates/tp3.conf.j2`, avec `listen_addresses` et `max_connections` lus dans les variables `pg_*` ;
- la tâche qui écrit ce fichier sur la VM avec le module `ansible.builtin.template`, vers `/etc/postgresql/{{ pg_version }}/main/conf.d/90-tp3.conf`, et qui notifie le handler ;
- le handler `Redémarrer PostgreSQL` ;
- la tâche qui garantit que le service est démarré et activé.

À retenir sur les tâches fournies :

- `python3-psycopg2` est requis par les modules `community.postgresql` ;
- `become_user: postgres` : les tâches SQL s'exécutent avec le compte système `postgres` ;
- `no_log: true` : le mot de passe n'apparaît pas dans la sortie.

Pour vérifier, sur la VM :

```bash
sudo -u postgres psql -c "SHOW max_connections;"
```

## Étape 6 : vérifier, prévisualiser, relancer

1. `ansible-playbook site.yml` : première exécution, lire le `PLAY RECAP`.
2. `ansible-playbook site.yml` : deuxième exécution, `changed=0` attendu.
3. Passer `pg_max_connections` à 80, puis `ansible-playbook site.yml --check --diff`. Lire la différence annoncée : rien n'est encore modifié.
4. `ansible-playbook site.yml` : le modèle change et le handler redémarre PostgreSQL. Vérifier avec `SHOW max_connections`.
5. Relancer : `changed=0`. Puis `terraform destroy` dans `envs/dev`, en gardant le compte de stockage de l'état.

Question : si le fichier de configuration était écrit par une commande shell (`echo … > fichier`), que montrerait la deuxième exécution ?

## Captures à garder

- `ansible-inventory --graph` et le ping.
- Le `PLAY RECAP` des deux premières exécutions.
- La différence affichée par `--check --diff`.
- `SHOW max_connections` après la modification.

## Question de réflexion

Le mot de passe de la base est en clair dans `group_vars`, donc dans Git. Quels risques, et comment le protéger sans le retirer du dépôt ?

## Pour la séance 5

- Pousser le dossier `tp3` sur la branche principale du dépôt du groupe, sans aucune clé privée.
- Détruire l'environnement dev : `terraform destroy` dans `envs/dev`.
- Garder le compte de stockage de l'état : il sert jusqu'au projet.
- Repérer dans `site.yml` ce qui est commun à tout serveur et ce qui est propre à PostgreSQL.

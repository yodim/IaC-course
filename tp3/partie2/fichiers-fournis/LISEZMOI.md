# Fichiers fournis pour le TP3, partie 2

- `app.py` : le tableau de bord Streamlit. À placer dans `roles/app/files/`.
- `mesures.csv` : 300 mesures de température **fictives** (5 villes, 60 jours). À placer dans `roles/postgres/files/`.

Le TP porte sur l'automatisation : ces deux fichiers n'ont pas à être modifiés.

L'application lit ses paramètres de connexion dans les variables d'environnement `PGHOST`, `PGDATABASE`, `PGUSER` et `PGPASSWORD`, et la table `mesures` (colonnes `jour`, `ville`, `temperature`).

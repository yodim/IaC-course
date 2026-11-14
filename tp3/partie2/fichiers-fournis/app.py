"""Tableau de bord du TP3 : lit la table mesures dans PostgreSQL.

Les paramètres de connexion (PGHOST, PGDATABASE, PGUSER, PGPASSWORD)
viennent du fichier d'environnement du service, écrit par Ansible.
"""

import pandas as pd
import psycopg
import streamlit as st

st.set_page_config(page_title="Tableau de bord TP3", layout="wide")
st.title("Températures journalières")
st.caption("Données d'exemple fictives, chargées dans PostgreSQL par Ansible.")


@st.cache_data(ttl=60)
def charger() -> pd.DataFrame:
    with psycopg.connect() as conn:
        lignes = conn.execute(
            "SELECT jour, ville, temperature FROM mesures ORDER BY jour, ville"
        ).fetchall()
    df = pd.DataFrame(lignes, columns=["jour", "ville", "temperature"])
    return df.astype({"temperature": float})


df = charger()
toutes = sorted(df["ville"].unique())
villes = st.multiselect("Villes", toutes, default=toutes)
vue = df[df["ville"].isin(villes)]

if vue.empty:
    st.info("Choisissez au moins une ville.")
    st.stop()

c1, c2, c3 = st.columns(3)
c1.metric("Mesures", len(vue))
c2.metric("Moyenne (°C)", f"{vue['temperature'].mean():.1f}")
c3.metric("Maximum (°C)", f"{vue['temperature'].max():.1f}")

st.line_chart(vue.pivot(index="jour", columns="ville", values="temperature"))
st.dataframe(vue, width="stretch", hide_index=True)

<p align="center">
  <img src="logo.png" alt="Credit Core Microfinance" width="420">
</p>

# Credit Core : base de données SQL et analyse du risque de crédit pour une microfinance

Conception d'une base de données SQL et analyse du risque de crédit pour une microfinance : gestion des prêts, remboursements, épargne et suivi du portefeuille à risque.

> ⚠️ **Toutes les données sont fictives.** Elles sont générées par un script Python pour simuler le fonctionnement d'une microfinance ivoirienne. Aucune donnée réelle n'est utilisée.

---

## 1. Le problème

Dans beaucoup de petites structures de microfinance, les clients, les prêts et les paiements sont suivis dans des fichiers séparés. Les conséquences :
- les échéances sont calculées à la main ;
- les retards sont découverts trop tard ;
- le risque du portefeuille n'est pas mesuré.

## 2. La problématique

> Comment concevoir une base de données qui **automatise** le cycle de vie d'un prêt, **protège l'intégrité** des données et permet d'**anticiper** les défauts de paiement ?

## 3. La solution

**Credit Core** est un système de données de bout en bout :

| Bloc | Contenu |
|---|---|
| **Base SQL** | 10 tables, clés étrangères, contraintes `CHECK`, index |
| **Règles automatiques** | Triggers : échéancier, remboursements, contrôles métier, audit |
| **Analyse** | Vues SQL : encours, PAR 30/90, performance des agents, score de risque client |
| **Dashboard** | Tableau de bord Power BI pour piloter le portefeuille |

## 4. Fonctionnalités

- **Génération automatique de l'échéancier** à la création d'un prêt (intérêt flat).
- **Règle métier** : un client ne peut avoir qu'un seul prêt non soldé.
- **Contrôle du produit** : le montant et la durée doivent respecter les limites du produit de crédit.
- **Remboursements** : mise à jour automatique de l'échéance, refus des surpaiements, passage du prêt à « soldé » quand tout est payé.
- **Journal d'audit** des opérations importantes.
- **Indicateurs de risque** : portefeuille à risque (PAR 30 / 90), encours, taux de remboursement.
- **Score de risque client** (0 à 100) : faible risque, risque moyen, risque élevé.

## 5. Schéma de la base

![Diagramme ER](diagramme_er.png)

Tables : `agence`, `agent`, `client`, `produit_credit`, `pret`, `echeancier`, `remboursement`, `compte`, `transaction_compte`, `audit_log`.

Tous les montants sont stockés en **entiers (FCFA)**, car le FCFA n'a pas de centimes.

## 6. Dashboard

![Dashboard Power BI](dashboard.png)

## 7. Résultats de la simulation

| Indicateur | Valeur |
|---|---|
| Clients | 3 000 |
| Prêts accordés | 5 055 |
| Échéances générées | 50 100 |
| Remboursements enregistrés | 44 167 |
| Encours de crédit | environ 146 M FCFA |
| PAR 30 | environ 11,9 % |
| Taux de remboursement | environ 98,4 % |

*Valeurs obtenues sur la simulation fournie. Elles peuvent varier si la date d'exécution change.*

## 8. Exemples de requêtes

**Indicateurs globaux**
```sql
SELECT * FROM v_kpi_global;
```

**Portefeuille réparti par tranche de retard**
```sql
SELECT * FROM v_par_tranches ORDER BY tranche;
```

**Les 20 clients à surveiller en priorité**
```sql
SELECT * FROM v_score_client
ORDER BY score ASC, nb_defauts DESC
LIMIT 20;
```

**Évolution mensuelle des décaissements, avec le cumul (fonction fenêtre)**
```sql
SELECT strftime('%Y-%m', date_decaissement) AS mois,
       SUM(montant) AS decaisse_fcfa,
       SUM(SUM(montant)) OVER (ORDER BY strftime('%Y-%m', date_decaissement)) AS cumul_fcfa
FROM pret
GROUP BY mois;
```

Les 13 questions métier complètes se trouvent dans [`05_analyses.sql`](05_analyses.sql).

## 9. Technologies

- **SQLite** : base de données
- **SQL** : requêtes, vues, triggers, index, transactions, fonctions fenêtres
- **Python** (bibliothèque standard) : génération des données
- **Power BI** : tableau de bord
- **dbdiagram.io / draw.io** : diagramme ER

## 10. Utiliser le projet

**Prérequis** : Python 3 installé.

```bash
git clone https://github.com/afrotechconstant-rgb/credit-core-microfinance.git
cd credit-core-microfinance
python 02_generer_donnees.py
```

Le script crée le fichier `microfinance.db` : il exécute le schéma, génère les données, puis crée les vues et les triggers. Ouvre ensuite la base avec **SQLiteStudio** ou **DB Browser for SQLite**.

> ⚠️ Relancer le script recrée les tables de `microfinance.db`.

Pour voir les règles métier fonctionner, exécute les blocs de [`06_demo_triggers.sql`](06_demo_triggers.sql).

## 11. Structure du dépôt

```
credit-core-microfinance/
├── README.md
├── logo.png
├── 01_schema.sql                    tables, contraintes, index
├── 02_generer_donnees.py            génération des données fictives
├── 03_vues.sql                      vues d'analyse (KPI, PAR, score)
├── 04_triggers_et_maintenance.sql   règles métier automatiques
├── 05_analyses.sql                  13 questions métier
├── 06_demo_triggers.sql             démonstration des triggers
├── Credit_core.pbix                 dashboard Power BI
├── Credit_Core_Presentation.pptx    présentation du projet
├── diagramme_er.png
└── dashboard.png
```

## 12. Limites et perspectives

- SQLite n'a pas de procédures stockées : les automatismes reposent sur des **triggers**.
- Le PAR est calculé à partir du capital des échéances non soldées (approximation pédagogique).
- Le score de risque utilise une formule simple, à but pédagogique.
- **Perspectives** : migration vers PostgreSQL / Supabase, modèle de **scoring par apprentissage supervisé**, application web de suivi des prêts.

## Auteur

**Djamba Constant Foksouna** : Étudiant en Data Science, fondateur de Djamba Group
Abidjan, Côte d'Ivoire

🔗 LinkedIn : [constant-djamba-foksouna](https://www.linkedin.com/in/constant-djamba-foksouna-4ba079392)

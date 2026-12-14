-- =====================================================================
-- MicroFin Core : Microfinance Loan Management Database (SQLite)
-- 01_schema.sql : tables, contraintes, index
-- Convention : tous les montants sont des ENTIERS en FCFA (pas de centimes)
-- Dates au format texte ISO : 'YYYY-MM-DD'
-- ATTENTION : ce script SUPPRIME puis recrée les tables ci-dessous.
-- =====================================================================

PRAGMA foreign_keys = OFF;

DROP TABLE IF EXISTS audit_log;
DROP TABLE IF EXISTS transaction_compte;
DROP TABLE IF EXISTS remboursement;
DROP TABLE IF EXISTS echeancier;
DROP TABLE IF EXISTS pret;
DROP TABLE IF EXISTS compte;
DROP TABLE IF EXISTS client;
DROP TABLE IF EXISTS produit_credit;
DROP TABLE IF EXISTS agent;
DROP TABLE IF EXISTS agence;

PRAGMA foreign_keys = ON;

-- ---------------------------------------------------------------------
-- Organisation
-- ---------------------------------------------------------------------
CREATE TABLE agence (
    id_agence      INTEGER PRIMARY KEY,
    nom_agence     TEXT NOT NULL UNIQUE,
    ville          TEXT NOT NULL,
    adresse        TEXT,
    telephone      TEXT,
    responsable    TEXT,
    date_creation  DATE NOT NULL
);

CREATE TABLE agent (
    id_agent       INTEGER PRIMARY KEY,
    nom            TEXT NOT NULL,
    prenom         TEXT NOT NULL,
    telephone      TEXT,
    id_agence      INTEGER NOT NULL REFERENCES agence(id_agence),
    date_embauche  DATE NOT NULL
);

-- ---------------------------------------------------------------------
-- Clients
-- ---------------------------------------------------------------------
CREATE TABLE client (
    id_client         INTEGER PRIMARY KEY,
    nom               TEXT NOT NULL,
    prenom            TEXT NOT NULL,
    sexe              TEXT NOT NULL CHECK (sexe IN ('F', 'M')),
    date_naissance    DATE,
    telephone         TEXT UNIQUE,
    ville             TEXT,
    activite          TEXT,
    revenu_mensuel    INTEGER CHECK (revenu_mensuel >= 0),
    id_agence         INTEGER NOT NULL REFERENCES agence(id_agence),
    id_agent          INTEGER REFERENCES agent(id_agent),
    date_inscription  DATE NOT NULL,
    statut            TEXT NOT NULL DEFAULT 'actif'
                      CHECK (statut IN ('actif', 'inactif', 'blackliste'))
);

-- ---------------------------------------------------------------------
-- Produits et prêts
-- ---------------------------------------------------------------------
CREATE TABLE produit_credit (
    id_produit    INTEGER PRIMARY KEY,
    nom_produit   TEXT NOT NULL UNIQUE,
    montant_min   INTEGER NOT NULL CHECK (montant_min > 0),
    montant_max   INTEGER NOT NULL CHECK (montant_max >= montant_min),
    taux_annuel   REAL NOT NULL CHECK (taux_annuel >= 0),   -- taux flat annuel en %
    duree_min     INTEGER NOT NULL CHECK (duree_min > 0),   -- en mois
    duree_max     INTEGER NOT NULL CHECK (duree_max >= duree_min)
);

CREATE TABLE pret (
    id_pret            INTEGER PRIMARY KEY,
    id_client          INTEGER NOT NULL REFERENCES client(id_client),
    id_produit         INTEGER NOT NULL REFERENCES produit_credit(id_produit),
    id_agent           INTEGER REFERENCES agent(id_agent),
    montant            INTEGER NOT NULL CHECK (montant > 0),
    taux_annuel        REAL NOT NULL CHECK (taux_annuel >= 0),
    duree_mois         INTEGER NOT NULL CHECK (duree_mois > 0),
    date_decaissement  DATE NOT NULL,
    date_fin_prevue    DATE,
    statut             TEXT NOT NULL DEFAULT 'en_cours'
                       CHECK (statut IN ('en_cours', 'en_retard', 'defaut', 'solde'))
);

-- Une ligne par échéance mensuelle à payer
CREATE TABLE echeancier (
    id_echeancier    INTEGER PRIMARY KEY,
    id_pret          INTEGER NOT NULL REFERENCES pret(id_pret),
    numero           INTEGER NOT NULL CHECK (numero > 0),
    date_echeance    DATE NOT NULL,
    montant_capital  INTEGER NOT NULL CHECK (montant_capital >= 0),
    montant_interet  INTEGER NOT NULL CHECK (montant_interet >= 0),
    montant_total    INTEGER NOT NULL CHECK (montant_total > 0),
    montant_paye     INTEGER NOT NULL DEFAULT 0 CHECK (montant_paye >= 0),
    statut           TEXT NOT NULL DEFAULT 'a_venir'
                     CHECK (statut IN ('a_venir', 'paye', 'partiel', 'impaye')),
    UNIQUE (id_pret, numero)
);

CREATE TABLE remboursement (
    id_remboursement  INTEGER PRIMARY KEY,
    id_echeancier     INTEGER NOT NULL REFERENCES echeancier(id_echeancier),
    id_pret           INTEGER NOT NULL REFERENCES pret(id_pret),
    date_paiement     DATE NOT NULL,
    montant           INTEGER NOT NULL CHECK (montant > 0),
    mode_paiement     TEXT NOT NULL
                      CHECK (mode_paiement IN ('especes', 'orange_money', 'mtn_momo', 'wave'))
);

-- ---------------------------------------------------------------------
-- Épargne
-- ---------------------------------------------------------------------
CREATE TABLE compte (
    id_compte       INTEGER PRIMARY KEY,
    id_client       INTEGER NOT NULL REFERENCES client(id_client),
    type_compte     TEXT NOT NULL DEFAULT 'epargne' CHECK (type_compte IN ('epargne', 'courant')),
    solde           INTEGER NOT NULL DEFAULT 0 CHECK (solde >= 0),
    date_ouverture  DATE NOT NULL,
    statut          TEXT NOT NULL DEFAULT 'actif' CHECK (statut IN ('actif', 'ferme'))
);

CREATE TABLE transaction_compte (
    id_transaction    INTEGER PRIMARY KEY,
    id_compte         INTEGER NOT NULL REFERENCES compte(id_compte),
    type_operation    TEXT NOT NULL CHECK (type_operation IN ('depot', 'retrait')),
    montant           INTEGER NOT NULL CHECK (montant > 0),
    date_transaction  DATE NOT NULL,
    canal             TEXT NOT NULL CHECK (canal IN ('agence', 'orange_money', 'mtn_momo', 'wave'))
);

-- ---------------------------------------------------------------------
-- Traçabilité
-- ---------------------------------------------------------------------
CREATE TABLE audit_log (
    id_audit          INTEGER PRIMARY KEY,
    table_nom         TEXT NOT NULL,
    operation         TEXT NOT NULL,
    id_enregistrement INTEGER,
    ancienne_valeur   TEXT,
    nouvelle_valeur   TEXT,
    date_operation    TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ---------------------------------------------------------------------
-- Index (accélèrent les JOIN, filtres et agrégations)
-- ---------------------------------------------------------------------
CREATE INDEX idx_client_agence      ON client(id_agence);
CREATE INDEX idx_client_agent       ON client(id_agent);
CREATE INDEX idx_pret_client        ON pret(id_client);
CREATE INDEX idx_pret_statut        ON pret(statut);
CREATE INDEX idx_pret_decaissement  ON pret(date_decaissement);
CREATE INDEX idx_echeance_pret      ON echeancier(id_pret);
CREATE INDEX idx_echeance_date      ON echeancier(date_echeance);
CREATE INDEX idx_echeance_statut    ON echeancier(statut);
CREATE INDEX idx_rembt_echeance     ON remboursement(id_echeancier);
CREATE INDEX idx_rembt_date         ON remboursement(date_paiement);
CREATE INDEX idx_trans_compte       ON transaction_compte(id_compte);
CREATE INDEX idx_audit_table        ON audit_log(table_nom, id_enregistrement);

-- =====================================================================
-- 03_vues.sql : vues d'analyse (tableau de bord, risque, performance)
-- Les vues relisent les tables à chaque appel : elles sont toujours à jour.
-- Date de référence = date du jour (date('now')).
-- =====================================================================

DROP VIEW IF EXISTS v_score_client;
DROP VIEW IF EXISTS v_performance_agent;
DROP VIEW IF EXISTS v_par_tranches;
DROP VIEW IF EXISTS v_kpi_global;
DROP VIEW IF EXISTS v_pret_risque;
DROP VIEW IF EXISTS v_echeance_detail;

-- ---------------------------------------------------------------------
-- 1. Détail de chaque échéance, avec les jours de retard
-- ---------------------------------------------------------------------
CREATE VIEW v_echeance_detail AS
SELECT
    e.id_echeancier,
    e.id_pret,
    e.numero,
    e.date_echeance,
    e.montant_capital,
    e.montant_total,
    e.montant_paye,
    e.montant_total - e.montant_paye AS montant_restant,
    e.statut,
    r.derniere_date_paiement,
    CASE
        WHEN e.statut = 'paye' AND r.derniere_date_paiement > e.date_echeance
            THEN CAST(julianday(r.derniere_date_paiement) - julianday(e.date_echeance) AS INTEGER)
        WHEN e.statut IN ('impaye', 'partiel', 'a_venir') AND e.date_echeance < date('now')
            THEN CAST(julianday('now') - julianday(e.date_echeance) AS INTEGER)
        ELSE 0
    END AS jours_retard
FROM echeancier e
LEFT JOIN (
    SELECT id_echeancier, MAX(date_paiement) AS derniere_date_paiement
    FROM remboursement
    GROUP BY id_echeancier
) r ON r.id_echeancier = e.id_echeancier;

-- ---------------------------------------------------------------------
-- 2. Risque par prêt : encours restant et retard actuel maximal
--    Encours (capital restant dû) = capital des échéances non soldées
-- ---------------------------------------------------------------------
CREATE VIEW v_pret_risque AS
SELECT
    p.id_pret,
    p.id_client,
    p.id_agent,
    p.id_produit,
    p.montant,
    p.date_decaissement,
    p.statut,
    COALESCE(SUM(CASE WHEN d.statut <> 'paye' THEN d.montant_capital END), 0) AS encours_capital,
    COALESCE(MAX(CASE WHEN d.statut <> 'paye' THEN d.jours_retard END), 0)     AS retard_actuel_jours
FROM pret p
LEFT JOIN v_echeance_detail d ON d.id_pret = p.id_pret
GROUP BY p.id_pret;

-- ---------------------------------------------------------------------
-- 3. Indicateurs globaux (KPI) : encours, PAR 30 / 90, taux de remboursement
-- ---------------------------------------------------------------------
CREATE VIEW v_kpi_global AS
SELECT
    (SELECT COUNT(*) FROM client)                                               AS nb_clients,
    (SELECT COUNT(*) FROM pret)                                                 AS nb_prets_total,
    (SELECT COUNT(*) FROM pret WHERE statut <> 'solde')                         AS nb_prets_actifs,
    SUM(encours_capital)                                                        AS encours_total_fcfa,
    ROUND(100.0 * SUM(CASE WHEN retard_actuel_jours > 30 THEN encours_capital END)
          / NULLIF(SUM(encours_capital), 0), 2)                                 AS par_30_pct,
    ROUND(100.0 * SUM(CASE WHEN retard_actuel_jours > 90 THEN encours_capital END)
          / NULLIF(SUM(encours_capital), 0), 2)                                 AS par_90_pct,
    (SELECT ROUND(100.0 * SUM(montant_paye) / SUM(montant_total), 2)
       FROM echeancier WHERE date_echeance <= date('now'))                      AS taux_remboursement_pct
FROM v_pret_risque
WHERE statut <> 'solde';

-- ---------------------------------------------------------------------
-- 4. Portefeuille à risque par tranche de retard
-- ---------------------------------------------------------------------
CREATE VIEW v_par_tranches AS
SELECT
    CASE
        WHEN retard_actuel_jours = 0   THEN '0 - A jour'
        WHEN retard_actuel_jours <= 30 THEN '1 - Retard 1 a 30 j'
        WHEN retard_actuel_jours <= 60 THEN '2 - Retard 31 a 60 j'
        WHEN retard_actuel_jours <= 90 THEN '3 - Retard 61 a 90 j'
        ELSE                                '4 - Retard > 90 j'
    END AS tranche,
    COUNT(*)                 AS nb_prets,
    SUM(encours_capital)     AS encours_fcfa
FROM v_pret_risque
WHERE statut <> 'solde'
GROUP BY tranche;

-- ---------------------------------------------------------------------
-- 5. Performance par agent de crédit
-- ---------------------------------------------------------------------
CREATE VIEW v_performance_agent AS
SELECT
    a.id_agent,
    a.prenom || ' ' || a.nom                    AS agent,
    ag.nom_agence,
    COUNT(DISTINCT r.id_client)                 AS nb_clients,
    COUNT(r.id_pret)                            AS nb_prets,
    SUM(r.montant)                              AS total_decaisse_fcfa,
    SUM(CASE WHEN r.statut <> 'solde' THEN r.encours_capital ELSE 0 END) AS encours_fcfa,
    ROUND(100.0 * SUM(CASE WHEN r.statut <> 'solde' AND r.retard_actuel_jours > 30
                           THEN r.encours_capital ELSE 0 END)
          / NULLIF(SUM(CASE WHEN r.statut <> 'solde' THEN r.encours_capital ELSE 0 END), 0), 2)
                                                AS par_30_pct
FROM agent a
JOIN agence ag        ON ag.id_agence = a.id_agence
LEFT JOIN v_pret_risque r ON r.id_agent = a.id_agent
GROUP BY a.id_agent;

-- ---------------------------------------------------------------------
-- 6. Score de risque client (0 à 100, 100 = client très fiable)
--    Formule pédagogique : 100 - 2 x retard moyen - 8 x échéances impayées
--                          - 25 x prêts en défaut  (minimum 0)
-- ---------------------------------------------------------------------
CREATE VIEW v_score_client AS
WITH stats AS (
    SELECT
        p.id_client,
        COUNT(DISTINCT p.id_pret)                                        AS nb_prets,
        AVG(d.jours_retard)                                              AS retard_moyen,
        SUM(CASE WHEN d.statut IN ('impaye', 'partiel')
                  AND d.date_echeance < date('now') THEN 1 ELSE 0 END)   AS nb_impayes,
        COUNT(DISTINCT CASE WHEN p.statut = 'defaut' THEN p.id_pret END) AS nb_defauts
    FROM pret p
    JOIN v_echeance_detail d ON d.id_pret = p.id_pret
    WHERE d.date_echeance < date('now')
    GROUP BY p.id_client
)
SELECT
    c.id_client,
    c.prenom || ' ' || c.nom AS client,
    s.nb_prets,
    ROUND(s.retard_moyen, 1) AS retard_moyen_jours,
    s.nb_impayes,
    s.nb_defauts,
    MAX(0, CAST(ROUND(100 - 2 * s.retard_moyen - 8 * s.nb_impayes - 25 * s.nb_defauts) AS INTEGER)) AS score,
    CASE
        WHEN 100 - 2 * s.retard_moyen - 8 * s.nb_impayes - 25 * s.nb_defauts >= 80 THEN 'Faible risque'
        WHEN 100 - 2 * s.retard_moyen - 8 * s.nb_impayes - 25 * s.nb_defauts >= 50 THEN 'Risque moyen'
        ELSE 'Risque eleve'
    END AS categorie
FROM stats s
JOIN client c ON c.id_client = s.id_client;

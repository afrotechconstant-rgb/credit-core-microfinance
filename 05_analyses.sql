-- =====================================================================
-- 05_analyses.sql : questions métier et leurs réponses SQL
-- Exécute chaque requête séparément (sélectionne-la puis Exécuter).
-- =====================================================================

-- Q1. Quels sont les indicateurs clés de la microfinance ?
SELECT * FROM v_kpi_global;

-- Q2. Comment se répartit le portefeuille selon le retard ? (PAR par tranche)
SELECT * FROM v_par_tranches ORDER BY tranche;

-- Q3. Quelle est l'évolution mensuelle des décaissements, avec le cumul ?
--     (fonction fenêtre : somme cumulée)
SELECT
    strftime('%Y-%m', date_decaissement)                         AS mois,
    COUNT(*)                                                     AS nb_prets,
    SUM(montant)                                                 AS decaisse_fcfa,
    SUM(SUM(montant)) OVER (ORDER BY strftime('%Y-%m', date_decaissement)) AS cumul_fcfa
FROM pret
GROUP BY mois
ORDER BY mois;

-- Q4. Classement des agences par encours et par PAR 30
SELECT
    ag.nom_agence,
    SUM(CASE WHEN r.statut <> 'solde' THEN r.encours_capital ELSE 0 END) AS encours_fcfa,
    ROUND(100.0 * SUM(CASE WHEN r.statut <> 'solde' AND r.retard_actuel_jours > 30
                           THEN r.encours_capital ELSE 0 END)
          / NULLIF(SUM(CASE WHEN r.statut <> 'solde' THEN r.encours_capital ELSE 0 END), 0), 2) AS par_30_pct,
    RANK() OVER (ORDER BY SUM(CASE WHEN r.statut <> 'solde' THEN r.encours_capital ELSE 0 END) DESC) AS rang_encours
FROM agence ag
JOIN client c       ON c.id_agence = ag.id_agence
JOIN v_pret_risque r ON r.id_client = c.id_client
GROUP BY ag.id_agence
ORDER BY rang_encours;

-- Q5. Top 10 des agents les plus performants (PAR 30 le plus bas, min. 100 prêts)
SELECT agent, nom_agence, nb_prets, encours_fcfa, par_30_pct
FROM v_performance_agent
WHERE nb_prets >= 100
ORDER BY par_30_pct ASC
LIMIT 10;

-- Q6. Quels clients sont à surveiller en priorité ? (score le plus bas)
SELECT * FROM v_score_client
ORDER BY score ASC, nb_defauts DESC
LIMIT 20;

-- Q7. Quel produit de crédit est le plus rentable et le plus risqué ?
SELECT
    pc.nom_produit,
    COUNT(*)                                             AS nb_prets,
    SUM(p.montant)                                       AS total_decaisse,
    ROUND(100.0 * SUM(CASE WHEN p.statut = 'defaut' THEN 1 ELSE 0 END) / COUNT(*), 2) AS taux_defaut_pct,
    (SELECT SUM(e.montant_interet) FROM echeancier e
       JOIN pret p2 ON p2.id_pret = e.id_pret
      WHERE p2.id_produit = pc.id_produit AND e.statut = 'paye')           AS interets_encaisses
FROM pret p
JOIN produit_credit pc ON pc.id_produit = p.id_produit
GROUP BY pc.id_produit
ORDER BY taux_defaut_pct DESC;

-- Q8. Les femmes remboursent-elles mieux que les hommes ? (taux de défaut par sexe)
SELECT
    c.sexe,
    COUNT(*) AS nb_prets,
    ROUND(100.0 * SUM(CASE WHEN p.statut = 'defaut' THEN 1 ELSE 0 END) / COUNT(*), 2) AS taux_defaut_pct,
    ROUND(AVG(p.montant)) AS montant_moyen_fcfa
FROM pret p
JOIN client c ON c.id_client = p.id_client
GROUP BY c.sexe;

-- Q9. Quelles activités sont les plus risquées ?
SELECT
    c.activite,
    COUNT(*) AS nb_prets,
    ROUND(100.0 * SUM(CASE WHEN p.statut IN ('defaut', 'en_retard') THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_en_difficulte
FROM pret p
JOIN client c ON c.id_client = p.id_client
GROUP BY c.activite
ORDER BY pct_en_difficulte DESC;

-- Q10. Quels modes de paiement sont utilisés pour rembourser ?
SELECT
    mode_paiement,
    COUNT(*)                                                            AS nb_paiements,
    SUM(montant)                                                        AS total_fcfa,
    ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM remboursement), 1)   AS part_pct
FROM remboursement
GROUP BY mode_paiement
ORDER BY nb_paiements DESC;

-- Q11. Clients fidèles : ceux qui ont eu au moins 3 prêts intégralement soldés
SELECT c.id_client, c.prenom || ' ' || c.nom AS client, COUNT(*) AS prets_soldes
FROM pret p
JOIN client c ON c.id_client = p.id_client
WHERE p.statut = 'solde'
GROUP BY c.id_client
HAVING COUNT(*) >= 3
ORDER BY prets_soldes DESC;

-- Q12. Les clients épargnants ont-ils moins de retards que les autres ?
SELECT
    CASE WHEN cp.id_client IS NULL THEN 'Sans epargne' ELSE 'Avec epargne' END AS groupe,
    COUNT(*) AS nb_prets,
    ROUND(100.0 * SUM(CASE WHEN p.statut IN ('defaut', 'en_retard') THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_en_difficulte
FROM pret p
LEFT JOIN compte cp ON cp.id_client = p.id_client
GROUP BY groupe;

-- Q13. Journal d'audit : dernières opérations enregistrées
SELECT * FROM audit_log ORDER BY id_audit DESC LIMIT 20;

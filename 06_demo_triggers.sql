-- =====================================================================
-- 06_demo_triggers.sql : démonstration du fonctionnement "vivant" de la base
-- Exécute les blocs un par un et observe les résultats.
-- Remplace les ID par des valeurs existantes si besoin.
-- =====================================================================

PRAGMA foreign_keys = ON;

-- ---------------------------------------------------------------------
-- DÉMO 1 : la règle "un seul prêt actif" bloque un nouveau prêt
-- (choisis d'abord un client en retard)
-- ---------------------------------------------------------------------
SELECT id_client FROM pret WHERE statut = 'en_retard' LIMIT 1;

-- Remplace 123 par l'id obtenu ci-dessus : doit afficher une erreur
INSERT INTO pret (id_client, id_produit, id_agent, montant, taux_annuel, duree_mois, date_decaissement)
VALUES (123, 1, 1, 100000, 24, 6, date('now'));

-- ---------------------------------------------------------------------
-- DÉMO 2 : décaissement atomique (transaction) + échéancier automatique
-- Choisis un client dont tous les prêts sont soldés :
-- ---------------------------------------------------------------------
SELECT c.id_client
FROM client c
WHERE NOT EXISTS (SELECT 1 FROM pret p WHERE p.id_client = c.id_client AND p.statut <> 'solde')
LIMIT 1;

BEGIN;
INSERT INTO pret (id_client, id_produit, id_agent, montant, taux_annuel, duree_mois, date_decaissement)
VALUES (25, 1, 1, 150000, 24, 6, date('now'));   -- remplace 25 par l'id obtenu
-- L'échéancier est créé automatiquement par le trigger :
SELECT * FROM echeancier WHERE id_pret = (SELECT MAX(id_pret) FROM pret);
COMMIT;   -- ou ROLLBACK; pour tout annuler

-- ---------------------------------------------------------------------
-- DÉMO 3 : enregistrer un remboursement met à jour l'échéance
-- ---------------------------------------------------------------------
INSERT INTO remboursement (id_echeancier, id_pret, date_paiement, montant, mode_paiement)
SELECT id_echeancier, id_pret, date('now'), montant_total, 'orange_money'
FROM echeancier
WHERE id_pret = (SELECT MAX(id_pret) FROM pret) AND numero = 1;

SELECT numero, montant_total, montant_paye, statut
FROM echeancier
WHERE id_pret = (SELECT MAX(id_pret) FROM pret);

-- ---------------------------------------------------------------------
-- DÉMO 4 : un surpaiement est refusé (doit afficher une erreur)
-- ---------------------------------------------------------------------
INSERT INTO remboursement (id_echeancier, id_pret, date_paiement, montant, mode_paiement)
SELECT id_echeancier, id_pret, date('now'), 999999, 'wave'
FROM echeancier
WHERE id_pret = (SELECT MAX(id_pret) FROM pret) AND numero = 2;

-- ---------------------------------------------------------------------
-- DÉMO 5 : tout est tracé dans le journal d'audit
-- ---------------------------------------------------------------------
SELECT * FROM audit_log ORDER BY id_audit DESC LIMIT 10;

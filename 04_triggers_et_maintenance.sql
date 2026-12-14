-- =====================================================================
-- 04_triggers_et_maintenance.sql
-- SQLite n'a pas de procédures stockées : on utilise des TRIGGERS pour
-- automatiser les règles métier, et un script de maintenance (en bas).
-- =====================================================================

DROP TRIGGER IF EXISTS trg_pret_un_seul_actif;
DROP TRIGGER IF EXISTS trg_pret_respect_produit;
DROP TRIGGER IF EXISTS trg_pret_apres_insert;
DROP TRIGGER IF EXISTS trg_pret_audit_statut;
DROP TRIGGER IF EXISTS trg_rembt_pas_de_surpaiement;
DROP TRIGGER IF EXISTS trg_rembt_apres_insert;
DROP TRIGGER IF EXISTS trg_echeance_solde_pret;

-- ---------------------------------------------------------------------
-- RÈGLE 1 : un client ne peut avoir qu'un seul prêt non soldé
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_pret_un_seul_actif
BEFORE INSERT ON pret
WHEN EXISTS (SELECT 1 FROM pret
             WHERE id_client = NEW.id_client
               AND statut IN ('en_cours', 'en_retard', 'defaut'))
BEGIN
    SELECT RAISE(ABORT, 'Refuse : ce client a deja un pret non solde');
END;

-- ---------------------------------------------------------------------
-- RÈGLE 2 : le montant et la durée doivent respecter le produit de crédit
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_pret_respect_produit
BEFORE INSERT ON pret
WHEN NEW.montant < (SELECT montant_min FROM produit_credit WHERE id_produit = NEW.id_produit)
  OR NEW.montant > (SELECT montant_max FROM produit_credit WHERE id_produit = NEW.id_produit)
  OR NEW.duree_mois < (SELECT duree_min FROM produit_credit WHERE id_produit = NEW.id_produit)
  OR NEW.duree_mois > (SELECT duree_max FROM produit_credit WHERE id_produit = NEW.id_produit)
BEGIN
    SELECT RAISE(ABORT, 'Refuse : montant ou duree hors limites du produit de credit');
END;

-- ---------------------------------------------------------------------
-- AUTOMATISATION 1 : à la création d'un prêt, génération de l'échéancier
--   (intérêt flat : même intérêt chaque mois ; le reste du capital est
--    ajouté à la dernière échéance)
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_pret_apres_insert
AFTER INSERT ON pret
BEGIN
    UPDATE pret
       SET date_fin_prevue = date(NEW.date_decaissement, '+' || NEW.duree_mois || ' months')
     WHERE id_pret = NEW.id_pret;

    INSERT INTO echeancier (id_pret, numero, date_echeance,
                            montant_capital, montant_interet, montant_total)
    SELECT NEW.id_pret,
           n.i,
           date(NEW.date_decaissement, '+' || n.i || ' months'),
           NEW.montant / NEW.duree_mois
             + CASE WHEN n.i = NEW.duree_mois THEN NEW.montant % NEW.duree_mois ELSE 0 END,
           CAST(NEW.montant * NEW.taux_annuel / 1200.0 + 0.5 AS INTEGER),
           NEW.montant / NEW.duree_mois
             + CASE WHEN n.i = NEW.duree_mois THEN NEW.montant % NEW.duree_mois ELSE 0 END
             + CAST(NEW.montant * NEW.taux_annuel / 1200.0 + 0.5 AS INTEGER)
    FROM (WITH RECURSIVE nums(i) AS (
              SELECT 1 UNION ALL SELECT i + 1 FROM nums WHERE i < NEW.duree_mois)
          SELECT i FROM nums) AS n;

    INSERT INTO audit_log (table_nom, operation, id_enregistrement, nouvelle_valeur)
    VALUES ('pret', 'INSERT', NEW.id_pret,
            'client=' || NEW.id_client || ' montant=' || NEW.montant || ' duree=' || NEW.duree_mois);
END;

-- ---------------------------------------------------------------------
-- AUTOMATISATION 2 : un remboursement met à jour son échéance
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_rembt_pas_de_surpaiement
BEFORE INSERT ON remboursement
WHEN NEW.montant > (SELECT montant_total - montant_paye
                    FROM echeancier WHERE id_echeancier = NEW.id_echeancier)
BEGIN
    SELECT RAISE(ABORT, 'Refuse : le montant depasse le reste a payer de cette echeance');
END;

CREATE TRIGGER trg_rembt_apres_insert
AFTER INSERT ON remboursement
BEGIN
    UPDATE echeancier
       SET montant_paye = montant_paye + NEW.montant,
           statut = CASE WHEN montant_paye + NEW.montant >= montant_total
                         THEN 'paye' ELSE 'partiel' END
     WHERE id_echeancier = NEW.id_echeancier;

    INSERT INTO audit_log (table_nom, operation, id_enregistrement, nouvelle_valeur)
    VALUES ('remboursement', 'INSERT', NEW.id_remboursement,
            'echeance=' || NEW.id_echeancier || ' montant=' || NEW.montant);
END;

-- ---------------------------------------------------------------------
-- AUTOMATISATION 3 : quand toutes les échéances sont payées, le prêt est soldé
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_echeance_solde_pret
AFTER UPDATE OF statut ON echeancier
WHEN NEW.statut = 'paye'
 AND NOT EXISTS (SELECT 1 FROM echeancier
                 WHERE id_pret = NEW.id_pret AND statut <> 'paye')
BEGIN
    UPDATE pret SET statut = 'solde' WHERE id_pret = NEW.id_pret;
END;

-- ---------------------------------------------------------------------
-- TRAÇABILITÉ : tout changement de statut d'un prêt est journalisé
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_pret_audit_statut
AFTER UPDATE OF statut ON pret
WHEN OLD.statut <> NEW.statut
BEGIN
    INSERT INTO audit_log (table_nom, operation, id_enregistrement, ancienne_valeur, nouvelle_valeur)
    VALUES ('pret', 'UPDATE_STATUT', NEW.id_pret, OLD.statut, NEW.statut);
END;

-- =====================================================================
-- MAINTENANCE : à exécuter régulièrement (équivalent d'une procédure)
-- Met à jour les échéances en retard et le statut de tous les prêts.
-- Sélectionne les 2 requêtes ci-dessous et exécute-les ensemble.
-- =====================================================================
-- UPDATE echeancier
--    SET statut = 'impaye'
--  WHERE statut = 'a_venir' AND date_echeance < date('now');
--
-- UPDATE pret
--    SET statut = CASE
--        WHEN NOT EXISTS (SELECT 1 FROM echeancier e
--                         WHERE e.id_pret = pret.id_pret AND e.statut <> 'paye') THEN 'solde'
--        WHEN COALESCE((SELECT MAX(d.jours_retard) FROM v_echeance_detail d
--                       WHERE d.id_pret = pret.id_pret AND d.statut <> 'paye'), 0) >= 90 THEN 'defaut'
--        WHEN COALESCE((SELECT MAX(d.jours_retard) FROM v_echeance_detail d
--                       WHERE d.id_pret = pret.id_pret AND d.statut <> 'paye'), 0) > 0 THEN 'en_retard'
--        ELSE 'en_cours'
--    END;

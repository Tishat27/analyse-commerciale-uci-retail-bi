-- =============================================================================
-- AUDIT FINAL DE QUALITÉ DES DONNÉES (DATA QUALITY CHECKS)
-- À exécuter après la création de faits_ventes, dim_produits et dim_clients
-- =============================================================================


-- =============================================================================
-- 1. INTÉGRITÉ DES CLÉS ET JOINTURES (MODÈLE EN ÉTOILE)
-- =============================================================================

-- 1A. Clés NULL ou orphelines vers dim_produits (doit retourner 0)
SELECT COUNT(*) AS produits_orphelins
FROM faits_ventes f
LEFT JOIN dim_produits p ON f.code_produit = p.code_produit
WHERE f.code_produit IS NULL OR p.code_produit IS NULL;

-- 1B. Clés NULL ou orphelines vers dim_clients (doit retourner 0)
SELECT COUNT(*) AS clients_orphelins
FROM faits_ventes f
LEFT JOIN dim_clients c ON f.id_client_final = c.id_client
WHERE f.id_client_final IS NULL OR c.id_client IS NULL;

-- 1C. Unicité de la clé primaire dans dim_clients (doit retourner 0 ligne)
SELECT id_client, COUNT(*) AS nb_lignes
FROM dim_clients
GROUP BY id_client
HAVING COUNT(*) > 1;


-- =============================================================================
-- 2. CONTRÔLE DES CODES PRODUITS ET DESCRIPTIONS (dim_produits)
-- =============================================================================

-- 2A. Unicité des codes produits dans dim_produits (doit retourner 0 ligne)
SELECT code_produit, COUNT(*) AS nb_lignes
FROM dim_produits
GROUP BY code_produit
HAVING COUNT(*) > 1;

-- 2B. Descriptions manquantes ou suspectes ('?', espaces superflus)
SELECT 
    COUNT(*) FILTER (WHERE description_corrigee IS NULL OR TRIM(description_corrigee) = '') AS desc_vides,
    COUNT(*) FILTER (WHERE description_corrigee LIKE '%?%') AS desc_avec_point_interrogation,
    COUNT(*) FILTER (WHERE description_corrigee != TRIM(description_corrigee)) AS desc_avec_espaces_bords
FROM dim_produits;


-- =============================================================================
-- 3. PRODUITS PHYSIQUES VS FRAIS / SERVICES (est_produit_physique)
-- =============================================================================

-- 3A. Synthèse par statut physique / hors catalogue
SELECT 
    p.est_produit_physique,
    COUNT(DISTINCT p.code_produit) AS nb_codes_distincts,
    COUNT(*) AS nb_lignes_ventes,
    ROUND(SUM(f.quantite * f.prix_unitaire_corrige)::numeric, 2) AS ca_net
FROM faits_ventes f
JOIN dim_produits p ON f.code_produit = p.code_produit
GROUP BY p.est_produit_physique;

-- 3B. Liste des codes marqués FALSE pour valider qu'il n'y a pas de faux positifs
SELECT DISTINCT code_produit, description_corrigee
FROM dim_produits
WHERE est_produit_physique = TRUE
ORDER BY code_produit;


-- =============================================================================
-- 4. PRIX UNITAIRES, QUANTITÉS ET ANNULATIONS / RETOURS (faits_ventes)
-- =============================================================================

-- 4A. Contrôle des prix corrigés et dates (doit être 0 pour les prix <= 0 et dates NULL)
SELECT 
    COUNT(*) FILTER (WHERE prix_unitaire IS NULL OR prix_unitaire <= 0) AS prix_invalides,
    COUNT(*) FILTER (WHERE date_facture IS NULL) AS dates_nulles
FROM faits_ventes;

SELECT*
FROM faits_ventes
WHERE prix_unitaire <=0;


-- 4B. Ventilation Ventes vs Retours / Annulations
SELECT 
   type_mouvement,
    COUNT(*) AS nb_lignes,
    SUM(quantite) AS quantite_totale,
    ROUND(SUM(quantite * prix_unitaire)::numeric, 2) AS impact_ca_net
FROM faits_ventes
GROUP BY 1
ORDER BY impact_ca_net DESC;


-- =============================================================================
-- 5. CONTRÔLE CLIENTS ET PAYS
-- =============================================================================

-- 5A. Répartition Clients identifiés vs Clients anonymes / repli
SELECT 
   statut_client,
    COUNT(DISTINCT id_client_final) AS nb_clients_distincts,
    COUNT(DISTINCT numero_facture) AS nb_factures_distinctes,
    ROUND(SUM(quantite * prix_unitaire)::numeric, 2) AS ca_net
FROM faits_ventes
GROUP BY 1;
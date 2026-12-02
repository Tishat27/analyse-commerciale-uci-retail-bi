-- =============================================================================
-- PHASE 1 : CRÉATION DE LA VUE INITIALE & APERÇU DES DONNÉES
-- =============================================================================
CREATE OR REPLACE VIEW vue_ventes  AS
SELECT 
    invoiceno   AS numero_facture,
    TRIM(stockcode)  AS code_produit,
    description AS description,
    quantity    AS quantite,
    invoicedate AS date_facture,
    unitprice   AS prix_unitaire,
    customerid  AS id_client,
    country     AS pays
FROM brutes_ecommerce;

-- Inspection rapide des 10 premières lignes
SELECT * 
FROM vue_ventes 
LIMIT 10;
-- =============================================================================
-- TRADUCTION DES PAYS VIA DICTIONNAIRE (AU TOUT DÉBUT)
-- =============================================================================

-- 1. Création du dictionnaire des pays
DROP TABLE IF EXISTS dico_pays;

CREATE TABLE dico_pays (
    pays_en VARCHAR(100) PRIMARY KEY,
    pays_fr VARCHAR(100) NOT NULL
);

INSERT INTO dico_pays (pays_en, pays_fr) VALUES
    ('United Kingdom',       'Royaume-Uni'),
    ('EIRE',                 'Irlande'),
    ('France',               'France'),
    ('Germany',              'Allemagne'),
    ('Netherlands',          'Pays-Bas'),
    ('Spain',                'Espagne'),
    ('Portugal',             'Portugal'),
    ('Belgium',              'Belgique'),
    ('Switzerland',          'Suisse'),
    ('Sweden',               'Suède'),
    ('Norway',               'Norvège'),
    ('Denmark',              'Danemark'),
    ('Finland',              'Finlande'),
    ('Italy',                'Italie'),
    ('Austria',              'Autriche'),
    ('Poland',               'Pologne'),
    ('Greece',               'Grèce'),
    ('Cyprus',               'Chypre'),
    ('Malta',                'Malte'),
    ('Iceland',              'Islande'),
    ('Lithuania',            'Lituanie'),
    ('Channel Islands',      'Îles Anglo-Normandes'),
    ('Australia',            'Australie'),
    ('Japan',                'Japon'),
    ('Singapore',            'Singapour'),
    ('Israel',               'Israël'),
    ('Lebanon',              'Liban'),
    ('Saudi Arabia',         'Arabie saoudite'),
    ('United Arab Emirates', 'Émirats arabes unis'),
    ('Bahrain',              'Bahreïn'),
    ('USA',                  'États-Unis'),
    ('Canada',               'Canada'),
    ('Brazil',               'Brésil'),
    ('RSA',                  'Afrique du Sud'),
    ('European Community',   'Union européenne'),
    ('Unspecified',          'Non précisé'),
	('Hong Kong',      'Hong Kong'),
    ('Thailand',       'Thaïlande'),
    ('Korea',          'Corée du Sud'),
    ('West Indies',    'Antilles'),
    ('Bermuda',        'Bermudes'),
    ('Nigeria',        'Nigéria'),
    ('Czech Republic', 'République tchèque');

-- 2. Préparation d'une table de travail avec ajout de la colonne traduite pays_fr
DROP TABLE IF EXISTS vue_ventes_francais;

CREATE TEMP TABLE vue_ventes_francais AS
SELECT 
    v.*,
    COALESCE(
        d.pays_fr,
        NULLIF(TRIM(v.pays), ''),
        'Non précisé'
    ) AS pays_fr
FROM vue_ventes v
LEFT JOIN dico_pays d
    ON UPPER(TRIM(v.pays)) = UPPER(d.pays_en);

-- 3. Contrôle : vérifier qu'aucun pays non vide n'a échappé au dictionnaire
SELECT DISTINCT 
    v.pays AS pays_original,
    v.pays_fr AS pays_traduit,
    COUNT(*) AS nb_lignes
FROM vue_ventes_francais v
LEFT JOIN dico_pays d
    ON UPPER(TRIM(v.pays)) = UPPER(d.pays_en)
WHERE d.pays_en IS NULL
  AND v.pays IS NOT NULL
  AND TRIM(v.pays) <> ''
GROUP BY v.pays, v.pays_fr
ORDER BY nb_lignes DESC;

-- 4. Remplacement de la colonne pays par la version française et suppression de pays_fr
UPDATE vue_ventes_francais
SET pays = pays_fr;

ALTER TABLE vue_ventes_francais
DROP COLUMN pays_fr;

-- =============================================================================
-- PHASE 2 : AUDIT DE QUALITÉ ET ANALYSE DE LA VOLUMÉTRIE
-- =============================================================================

-- 1. Contrôle global des valeurs manquantes (NULL) sur les clés transactionnelles
SELECT 
    COUNT(CASE WHEN numero_facture IS NULL THEN 1 END) AS nb_factures_null,
    COUNT(CASE WHEN code_produit IS NULL THEN 1 END)   AS nb_codes_null
FROM vue_ventes_francais;

-- 2. Analyse de la cohérence relationnelle (Codes vs Descriptions)
SELECT 
    COUNT(DISTINCT code_produit) AS nb_codes_distincts,
    COUNT(DISTINCT description)  AS nb_descriptions_distinctes
FROM vue_ventes_francais;

-- 3. Analyse croisée détaillée des associations code / description
SELECT DISTINCT code_produit, description
FROM vue_ventes_francais
ORDER BY code_produit;

-- 4. Analyse morphologique des formats de codes produits
SELECT 
    -- On remplace les chiffres par '9' et les lettres par 'A'
    REGEXP_REPLACE(
        REGEXP_REPLACE(code_produit, '[0-9]', '9', 'g'),
        '[A-Za-z]', 'A', 'g'
    ) AS structure_masque,
    
    COUNT(DISTINCT code_produit) AS nombre_de_produits,
    
    -- On affiche quelques exemples réels pour chaque structure détectée
    MIN(code_produit) AS exemple_1,
    MAX(code_produit) AS exemple_2
FROM vue_ventes_francais
GROUP BY 1
ORDER BY nombre_de_produits DESC;


-- =============================================================================
-- PHASE 3 : CORRECTION DES CODES PRODUITS, DESCRIPTIONS ET CRÉATION DE dim_produits
-- =============================================================================

-- 1. Création de la table intermédiaire avec nettoyage initial des codes produits
DROP TABLE IF EXISTS ventes_code_corriges;
CREATE TEMP TABLE ventes_code_corriges AS
SELECT 
    numero_facture,
    
    -- Correction du code produit au cas par cas
    CASE 
        -- Règle 1 : Mettre la lettre finale en majuscule pour les codes de structure 99999a/99999A
        WHEN code_produit ~ '^[0-9]{5}[a-z]$' THEN UPPER(code_produit)
        WHEN code_produit ~ '^[0-9]{5}[a-z]{2}$' THEN UPPER(code_produit)
        -- Règle 2 (Exemple futur) : Remplacer un code spécifique mal saisi
        -- WHEN code_produit = 'POSTAGE_ERR' THEN 'POST'
        
        -- Par défaut : conserver le code produit original
        ELSE UPPER(code_produit)
    END AS code_produit,
	
	TRIM(description) AS description,
 
    
    quantite,
    date_facture,
    prix_unitaire,
    id_client,
    pays

FROM vue_ventes_francais
WHERE UPPER(TRIM(code_produit)) NOT IN ('TEST001', 'TEST002');--Retrait apres avoir verifier la description et le ca associe;


/*SELECT 
    COUNT(DISTINCT code_produit) AS nb_codes_distincts,
    COUNT(DISTINCT description)  AS nb_descriptions_distinctes
FROM ventes_code_corriges;



-- 2. Analyse des conflits et des variantes valides
WITH codes_multiples AS (
    SELECT code_produit
    FROM ventes_code_corriges
    WHERE description IS NOT NULL 
      AND description NOT LIKE '%?%' 
      AND description != LOWER(description)
    GROUP BY code_produit
    HAVING COUNT(DISTINCT description) > 1
)
SELECT DISTINCT 
    v.code_produit, 
    v.description
FROM ventes_code_corriges v
JOIN codes_multiples c ON v.code_produit = c.code_produit
WHERE v.description IS NOT NULL 
  AND v.description NOT LIKE '%?%' 
  AND v.description != LOWER(v.description)
ORDER BY v.description;
*/

-- 3. Construction de la table de dimension des produits (dim_produits)
DROP TABLE IF EXISTS dim_produits;
CREATE TABLE dim_produits AS
WITH descriptions_valides AS (
    SELECT DISTINCT 
        code_produit, 
        description
    FROM ventes_code_corriges
    WHERE description IS NOT NULL 
      AND description NOT LIKE '%?%' 
      AND description != LOWER(description)
),
produits AS (
    SELECT DISTINCT v.code_produit, v.description, dv.description AS description_valide
    FROM ventes_code_corriges v
    LEFT JOIN descriptions_valides dv ON v.code_produit = dv.code_produit
),
classement_descriptions AS (
    SELECT 
        code_produit,
        description_valide,
        description,
        ROW_NUMBER() OVER (
            PARTITION BY code_produit 
            ORDER BY COALESCE(LENGTH(description_valide), 0) DESC
        ) AS rang
    FROM produits
)
SELECT 
    code_produit, 
    LTRIM(description_valide) AS description_corrigee,
    description AS ancienne_description,
   CASE
    WHEN UPPER(TRIM(code_produit)) IN (
        'POST', 'DOT', 'M', 'D', 'S', 'B',
        'C2', 'C3', 'BANK CHARGES', 'AMAZONFEE',
        'CRUK', 'ADJUST', 'ADJUST2', 'PADS'
    )
    OR UPPER(TRIM(code_produit)) LIKE 'GIFT%'
        THEN FALSE
    ELSE TRUE
END AS est_produit_physique
FROM classement_descriptions
WHERE rang = 1 
ORDER BY code_produit;

-- 4. Propagation des descriptions pour les codes avec description nulle
WITH propagation_famille AS (
    SELECT 
        code_produit,
        FIRST_VALUE(description_corrigee) OVER (
            PARTITION BY LEFT(code_produit, 5) 
            ORDER BY LENGTH(description_corrigee) DESC 
            RANGE BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
        ) AS description_heritee
    FROM dim_produits
    WHERE description_corrigee IS NOT NULL 
)
UPDATE dim_produits dp
SET description_corrigee = pf.description_heritee
FROM propagation_famille pf
WHERE dp.code_produit = pf.code_produit
  AND dp.description_corrigee IS NULL;

-- Cas irréductibles restants
UPDATE dim_produits
SET description_corrigee = 'PRODUIT DIVERS / VARIANTE ' || code_produit
WHERE description_corrigee IS NULL;




SELECT *
FROM dim_produits
ORDER BY code_produit;

SELECT *
FROM dim_produits
WHERE ancienne_description IS NULL
ORDER BY code_produit;


SELECT  
    COUNT(DISTINCT v.code_produit) AS nb_codes_distincts,
    COUNT(DISTINCT d.description_corrigee)  AS nb_descriptions_distinctes
FROM ventes_code_corriges v
JOIN dim_produits d ON v.code_produit=d.code_produit;


SELECT 
    code_produit, 
    COUNT(*) AS nombre_occurrences
FROM dim_produits
GROUP BY code_produit
HAVING COUNT(*) > 1
ORDER BY nombre_occurrences DESC;

--Résultat : Le nombre de code produit est maintenant supérieur au nombre de description, 
-- on a plusieurs code qui ont la même description


SELECT 
    description_corrigee, 
    COUNT(DISTINCT code_produit) AS nb_codes_differents
FROM dim_produits
GROUP BY description_corrigee
HAVING COUNT(DISTINCT code_produit) > 1
ORDER BY nb_codes_differents DESC;

---Conclusion: les codes produit et leur description associée ont été corrigées et stockés 
--dans la table dim_produits. Il n'y a rien d'abberants que des produits avec des numéros 
--quasi similaire aient des description similaire




-- =============================================================================
-- PHASE 4 : VÉRIFICATION ET CORRECTION DES DONNÉES QUANTITATIVES (Prix, Quantité, Date)
-- =============================================================================

-- 1. Audit des anomalies quantitatives
SELECT * FROM ventes_code_corriges WHERE quantite <= 0; -- Retours / annulations
SELECT * FROM ventes_code_corriges WHERE date_facture IS NULL; -- Dates nulles
SELECT * FROM ventes_code_corriges WHERE prix_unitaire <= 0 ORDER BY prix_unitaire; -- Dettes et prix nuls
--Prix nul correspond à un inventaire


-- 2. CLASSIFICATION DU TYPE DE MOUVEMENT (AVANT TRAITEMENT CLIENT)
-- On conserve les prix d'origine sans imputation (prix nuls/négatifs = inventaire / charges / ajustements)
DROP TABLE IF EXISTS temp_ventes_mouvements;

CREATE TEMP TABLE temp_ventes_mouvements AS
SELECT 
    v.*,
    COALESCE(p.est_produit_physique, FALSE) AS est_produit_physique,
    CASE
        -- 4. Inventaire : prix NULL ou égal à 0 et quantité renseignée (non nulle)
        WHEN (v.prix_unitaire IS NULL OR v.prix_unitaire = 0)
         AND v.quantite IS NOT NULL
         AND v.quantite <> 0
            THEN '4 - Inventaire'

        -- 3. Paiement / Charges : code produit non physique et (quantité < 0 ou prix < 0)
        WHEN COALESCE(p.est_produit_physique, FALSE) = FALSE
         AND (v.quantite < 0 OR v.prix_unitaire < 0)
            THEN '3 - Paiement / Charges'

        -- 2. Retour / Annulation : facture commençant par 'C' ou quantité négative (hors charges déjà traitées)
        WHEN LEFT(COALESCE(v.numero_facture, ''), 1) = 'C'
         OR v.quantite < 0
            THEN '2 - Retour / Annulation'

        -- 1. Vente : quantité positive et prix unitaire strictement positif
        WHEN v.quantite > 0
         AND v.prix_unitaire > 0
            THEN '1 - Vente'

        -- 5. Cas résiduels à auditer
        ELSE '5 - Autre / À vérifier'
    END AS type_mouvement
FROM ventes_code_corriges v
LEFT JOIN dim_produits p
    ON v.code_produit = p.code_produit;


-- =============================================================================
-- PHASE 5 : VÉRIFICATION DES ID CLIENTS ET DES PAYS
-- =============================================================================

SELECT COUNT(DISTINCT id_client) AS nb_id_client,
       COUNT(DISTINCT pays) AS nb_pays
FROM temp_ventes_mouvements;

SELECT * FROM temp_ventes_mouvements WHERE id_client IS NULL;
SELECT * FROM temp_ventes_mouvements WHERE pays IS NULL;

SELECT pays
FROM temp_ventes_mouvements 
GROUP BY pays;

SELECT *
FROM temp_ventes_mouvements 
WHERE pays LIKE 'Non précisé';



-- Confirmer qu'une facture est liée à un seul client et un seul pays
SELECT numero_facture, 
       COUNT(DISTINCT id_client) AS nb_clients, 
       COUNT(DISTINCT pays) AS nb_pays
FROM temp_ventes_mouvements
GROUP BY numero_facture
HAVING COUNT(DISTINCT id_client) > 1 
   OR COUNT(DISTINCT pays) > 1;

-- Factures par client
SELECT id_client, COUNT(DISTINCT numero_facture) AS nb_factures
FROM temp_ventes_mouvements
WHERE id_client IS NOT NULL
GROUP BY id_client
HAVING COUNT(DISTINCT numero_facture) > 1;

-- Taux de lignes/factures sans id_client sur l'ensemble
WITH tous_clients AS (
    SELECT DISTINCT numero_facture, pays, id_client
    FROM temp_ventes_mouvements
)
SELECT
    COUNT(*) AS nb_lignes,
    SUM(CASE WHEN id_client IS NULL THEN 1 ELSE 0 END) AS nb_id_null,
    ROUND(
        100.0 * SUM(CASE WHEN id_client IS NULL THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0),
        2
    ) AS pct_id_null
FROM tous_clients;


-- =============================================================================
-- ÉTAPE 1 : ENRICHISSEMENT CLIENT SELON LE TYPE DE MOUVEMENT
-- Pour '3 - Paiement / Charges', '4 - Inventaire' et '5 - Autre / À vérifier',
-- il n'y a pas de client commercial réel : on isole ces lignes.
-- =============================================================================
DROP TABLE IF EXISTS temp_ventes_enrichies;

CREATE TEMP TABLE temp_ventes_enrichies AS
WITH candidat_par_facture AS (
    SELECT 
        numero_facture,
        MIN(id_client) AS id_client_candidat
    FROM temp_ventes_mouvements
    WHERE type_mouvement IN ('1 - Vente', '2 - Retour / Annulation')
      AND id_client IS NOT NULL
    GROUP BY numero_facture
)
SELECT 
    m.*,
    CASE 
        WHEN m.type_mouvement NOT IN ('1 - Vente', '2 - Retour / Annulation')
            THEN 'NON APPLICABLE - HORS CLIENT'
        WHEN m.id_client IS NOT NULL 
            THEN 'CLIENT IDENTIFIABLE'
        WHEN c.id_client_candidat IS NOT NULL 
            THEN 'CANDIDAT A RECUPERER'
        ELSE 'CLIENT NON_IDENTIFIABLE'
    END AS statut_client,
    CASE 
        WHEN m.type_mouvement NOT IN ('1 - Vente', '2 - Retour / Annulation')
            THEN 'HORS_CLIENT_' || COALESCE(m.pays, 'INCONNU')
        ELSE COALESCE(
            m.id_client, 
            c.id_client_candidat, 
            'INCONNU_' || COALESCE(m.pays, 'INCONNU')
        )
    END AS id_client_final
FROM temp_ventes_mouvements m
LEFT JOIN candidat_par_facture c 
    ON m.numero_facture = c.numero_facture;


-- =============================================================================
-- ÉTAPE 2 : CRÉATION DE DIM_CLIENTS (Unique par id_client)
-- =============================================================================
DROP TABLE IF EXISTS dim_clients;

CREATE TABLE dim_clients AS
SELECT DISTINCT ON (id_client_final)
    id_client_final AS id_client,
    statut_client
FROM temp_ventes_enrichies
ORDER BY 
    id_client_final,
    CASE statut_client
        WHEN 'CLIENT IDENTIFIABLE' THEN 1
        WHEN 'CANDIDAT A RECUPERER' THEN 2
        WHEN 'CLIENT NON_IDENTIFIABLE' THEN 3
        ELSE 4
    END;

select *
from dim_clients;

-- =============================================================================
-- ÉTAPE 3 : CRÉATION DE LA TABLE DE FAITS (faits_ventes)
-- =============================================================================
DROP TABLE IF EXISTS faits_ventes;

CREATE TABLE faits_ventes AS
SELECT *
FROM temp_ventes_enrichies;

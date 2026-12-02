-- =========================================================================
-- ÉTAPE 1 : CHOIX DE LA STRATÉGIE (Décommente la ligne de ton choix)
-- =========================================================================

-- OPTION A : Tout effacer et repartir de zéro (Remet la table à neuf)
-- DROP TABLE IF EXISTS brutes_ecommerce;

-- OPTION B : Garder la table mais vider uniquement les anciennes données
-- TRUNCATE TABLE brutes_ecommerce;

-- OPTION C : Ne rien faire si la table existe déjà (Conserve les données)
-- (Laisse les deux lignes du dessus commentées)


-- =========================================================================
-- ÉTAPE 2 : CRÉATION DE LA TABLE (Sécurisée)
-- =========================================================================
-- "IF NOT EXISTS" évite l'erreur si la table existe déjà et qu'on veut la garder
CREATE TABLE IF NOT EXISTS brutes_ecommerce (
    InvoiceNo VARCHAR(50),
    StockCode VARCHAR(50),
    Description TEXT,
    Quantity INT,
    InvoiceDate TIMESTAMP,
    UnitPrice NUMERIC(10, 2),
    CustomerID VARCHAR(50),
    Country VARCHAR(100)
);


--Vérifier les colonnes et le nombre de lignes contenues dans la table

SELECT *
FROM brutes_ecommerce
LIMIT 10;

SELECT 
    COUNT(*) AS total_lignes,
    CASE 
        WHEN COUNT(*) = 0 THEN 'ACTION REQUISE : La table est vide. Fais un clic droit sur brutes_ecommerce > Import/Export... pour charger ton CSV.'
        ELSE 'OK : La table contient des données.'
    END AS message_instruction
FROM brutes_ecommerce;


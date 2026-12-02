
# Analyse E-Commerce & Modélisation Décisionnelle — UCI Online Retail II (SQL + Power BI)

## 1. Présentation du Projet
Ce projet de bout en bout (*end-to-end*) vise à nettoyer, structurer et analyser le jeu de données **UCI Online Retail II** (transactions e-commerce enregistrées du **1er décembre 2009 au 9 décembre 2011**, soit 24 mois glissants).

L'objectif est de transformer des données brutes hétérogènes en un **modèle dimensionnel en étoile** exploitable dans **Power BI**, afin d'accompagner le pilotage commercial, la connaissance client, le diagnostic opérationnel des retours et de la démarque/charges, ainsi que l'anticipation des ventes.

### Stack Technique
* **Base de données & ETL :** PostgreSQL (SQL)
* **Modélisation sémantique & BI :** Power BI Desktop (modèle en étoile, mesures DAX avec fonctions `WINDOW`, paramètres *What-If*, *Forecast* natif)
* **Versioning & Documentation :** Git / GitHub

---

## 2. Pipeline de Nettoyage & Préparation des Données (PostgreSQL)
Le traitement SQL est structuré en phases séquentielles afin de préserver la traçabilité des anomalies et la fiabilité de chaque table :

* **Initialisation & Traduction Géographique (`vue_ventes`, `dico_pays`, `vue_ventes_francais`)**
  * Renommage et standardisation des colonnes (`numero_facture`, `code_produit`, `description`, `quantite`, `date_facture`, `prix_unitaire`, `id_client`, `pays`) depuis `brutes_ecommerce`.
  * Traduction des libellés pays vers le français via une table de référence `dico_pays` (avec repli sur `'Non précisé'` si nécessaire) et contrôle des pays non mappés.
* **Audit Qualité & Morphologie des Codes (Phase 2)**
  * Contrôle des valeurs manquantes sur `numero_facture` et `code_produit`, comparaison du nombre de codes vs descriptions distinctes, et analyse de la structure des codes produits via expressions régulières (`REGEXP_REPLACE`).
* **Normalisation Catalogue & Création de `dim_produits` (Phase 3)**
  * Harmonisation des codes produits en majuscules (`UPPER(code_produit)`), nettoyage des espaces (`TRIM`) et retrait des lignes de test (`TEST001`, `TEST002`).
  * Sélection d'une description canonique par `code_produit` (en écartant les descriptions nulles, contenant `?` ou entièrement en minuscules) via `ROW_NUMBER()`, complétée par propagation sur la racine du code (`LEFT(code_produit, 5)`) puis par un libellé de repli (`PRODUIT DIVERS / VARIANTE ...`).
  * Ajout de l'attribut booléen `est_produit_physique` (`FALSE` pour les codes frais/services/ajustements tels que `POST`, `DOT`, `M`, `D`, `S`, `B`, `C2`, `C3`, `BANK CHARGES`, `AMAZONFEE`, `CRUK`, `ADJUST`, `ADJUST2`, `PADS` ou `GIFT%` ; `TRUE` pour les articles catalogue).
* **Analyse Quantitative & Classification des Mouvements (`temp_ventes_mouvements`)**
  * **Choix méthodologique (sans imputation artificielle de prix) :** les prix nuls, nuls-zéro ou négatifs ne sont pas imputés artificiellement, car l'audit montre qu'ils correspondent majoritairement à des opérations d'inventaire (démarque, pertes, dommages), des charges/frais ou des ajustements non commerciaux.
  * Création en amont du traitement client de la colonne `type_mouvement` :
    * `1 - Vente` : `quantite > 0` et `prix_unitaire > 0`.
    * `2 - Retour / Annulation` : facture préfixée par `'C'` ou `quantite < 0` (hors charges déjà classées).
    * `3 - Paiement / Charges` : article non physique (`est_produit_physique = FALSE`) et (`quantite < 0` ou `prix_unitaire < 0`).
    * `4 - Inventaire` : prix unitaire `NULL` ou `= 0` et quantité renseignée (`<> 0`).
    * `5 - Autre / À vérifier` : cas résiduels à auditer.
* **Traitement Client & Modélisation en Étoile (`dim_clients`, `faits_ventes`, `dim_calendrier`)**
  * Vérification de la cohérence `id_client` / `pays` par facture et récupération d'un `id_client` candidat sur la même facture lorsque disponible pour les mouvements commerciaux (`1 - Vente`, `2 - Retour / Annulation`).
  * **Isolement des mouvements hors client :** pour `3 - Paiement / Charges`, `4 - Inventaire` et `5 - Autre / À vérifier`, attribution du statut `'NON APPLICABLE - HORS CLIENT'` et d'un identifiant dédié `'HORS_CLIENT_' || pays` afin de ne pas fausser l'analyse des clients commerciaux (tout en conservant `'INCONNU_' || pays` pour les ventes/retours sans identifiant client).
  * **Structuration en modèle en étoile :** `faits_ventes` au centre, reliée en `1:*` à `dim_produits` (clé unique `code_produit`), `dim_clients` (clé unique `id_client` avec priorité de statut) et `dim_calendrier` (avec tri personnalisé des mois/jours et gestion des créneaux horaires).

---

## 3. Modèle Sémantique & Mesures DAX Clés
* **CA Brut :** somme des montants (`quantite * prix_unitaire`) sur les ventes (`type_mouvement = "1 - Vente"`).
* **Montant Retours / Annulations :** valeur absolue des montants sur les retours/annulations (`type_mouvement = "2 - Retour / Annulation"`).
* **CA Net :** somme nette des montants sur le périmètre commercial (`1 - Vente` et `2 - Retour / Annulation`), intégrant l'impact des retours/annulations tout en isolant l'inventaire et les charges.
* **Quantité Nette & Panier Moyen :** volume net vendu et `CA Net` rapporté au nombre de factures distinctes (`DISTINCTCOUNT(numero_facture)`).
* **Comparaison N-1 & YoY :** `CA Net N-1` via `SAMEPERIODLASTYEAR('Date'[Date])` et taux de croissance YoY (valide sur l'ensemble de 2011 grâce à l'historique dès décembre 2009, avec vigilance sur décembre 2011 arrêté au 9 du mois).
* **Analyses Avancées :** part de CA cumulé client (**Pareto 80/20** calculée via `WINDOW`), distinction **Nouveaux clients vs Clients récurrents** (comparaison mois d'achat vs mois du premier achat), **Taux de retour %** et simulation de variation de prix (**What-If** avec élasticité contrôlée).

---

## 4. Architecture du Rapport Power BI (5 Pages Thématiques)

### Page 1 — Vue d'ensemble & Dynamique Globale (*Executive Summary*)
* **Objectif :** Vision macro de la performance commerciale (décembre 2009 – décembre 2011), de la saisonnalité et du poids du marché domestique (Royaume-Uni vs International).
* **Visuels :** Cartes KPI (`CA Net`, `Quantité Nette`, `Panier Moyen`, `Croissance CA YoY %`), évolution mensuelle du CA brut et net, répartition géographique domestique vs international et classement des marchés secondaires.

### Page 2 — Catalogue, Prix & Élasticité (*Product Performance*)
* **Objectif :** Identifier les moteurs du catalogue (filtré sur `est_produit_physique = TRUE`) et simuler l'impact d'une variation tarifaire.
* **Visuels :** Top 10 produits par CA Net, graphique de dispersion (*Scatter Plot*) croisant prix moyen et quantité nette vendue, évolution mensuelle du prix moyen et simulateur tarifaire *What-If*.

### Page 3 — Clients, Segmentation & Rétention (*Customer Insights*)
* **Objectif :** Mesurer la concentration du CA sur les clients identifiés et la dynamique entre acquisition et fidélisation.
* **Visuels :** Évolution mensuelle du panier moyen, courbe de Pareto (**part du CA cumulé par client**) et graphique en aires empilées 100 % (**Nouveaux clients vs Clients récurrents**).

### Page 4 — Diagnostic de Croissance & Risques Opérationnels (*The "Why"*)
* **Objectif :** Expliquer les écarts de performance par zone/produit/client, auditer les pertes liées aux retours et identifier les pics horaires.
* **Visuels :** Arbre de décomposition (*Decomposition Tree*) du CA Net, graphique combiné mensuel des montants perdus en retours/annulations et du `Taux de Retour %`, et matrice *Heatmap* **Jours de la semaine × Créneaux horaires**.

### Page 5 — Prévisions & Recommandations (*Forecasting & Prescriptive*)
* **Objectif :** Projeter la trajectoire à court/moyen terme sur une série mensuelle continue et formuler des actions métier mesurables.
* **Visuels :** Graphique en courbes avec **Prévision (*Forecast*)** native Power BI (intervalle de confiance à 95 % et saisonnalité annuelle sur 12 mois) et synthèse des recommandations prescriptives.

---

## 5. Recommandations Business & Plan d'Action
1. **Capitaliser sur les pics saisonniers et créneaux porteurs (Pages 1 & 4) :** concentrer les campagnes promotionnelles et l'envoi d'emails sur les jours ouvrés et plages horaires à plus forte conversion (`10h–15h`), et anticiper l'approvisionnement avant les pics de fin d'année (Q4).
   * *KPI de suivi :* Part du `CA Net` sur les créneaux critiques (`10h–15h`) et croissance du CA Q4.
2. **Fidéliser le noyau de clients et convertir les nouveaux acheteurs (Page 3) :** déployer un suivi dédié aux clients récurrents à forte contribution (Pareto) et automatiser des relances post-achat pour transformer les nouveaux clients identifiés en acheteurs réguliers.
   * *KPI de suivi :* Part du `CA Clients Récurrents` et taux de réachat à 90 jours.
3. **Maîtriser les retours, la démarque et le pilotage catalogue (Pages 2 & 4) :** maintenir l'isolation systématique des mouvements d'inventaire/charges (`3 - Paiement / Charges`, `4 - Inventaire`) et des articles non physiques (`est_produit_physique = FALSE`), auditer les références et créneaux générant le plus de retours/annulations, et encadrer les ajustements tarifaires sur les produits sensibles au prix.
   * *KPI de suivi :* `Taux de Retour %` (`[Montant Retours / Annulations] / [CA Brut]`) et `CA Net` par référence physique.

---

## 6. Limites Méthodologiques & Pistes d'Amélioration
* **Fin de période partielle :** décembre 2011 s'arrête au 9 du mois ; il est exclu du calcul de tendance de la prévision (*Ignorer les derniers = 1*) et doit être analysé à périmètre comparable pour le YoY.
* **Données de stock absentes :** le dataset ne contient pas les niveaux de stock en temps réel ; les recommandations logistiques s'appuient donc sur l'historique des volumes vendus et des mouvements d'inventaire constatés (`4 - Inventaire`).
* **Évolutions possibles :** automatiser l'exécution du pipeline SQL, précalculer `date_premier_achat` en SQL dans `faits_ventes` pour accélérer la Page 3, et enrichir le modèle avec une segmentation RFM.
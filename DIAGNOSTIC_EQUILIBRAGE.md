# Kemet — Diagnostic d’équilibrage

Godot 4.7.1, mode sans affichage. Cartes 1337, 4242 et 9001. Chaque essai dure 30 minutes simulées. Les décisions et relevés sont espacés de 10 secondes.

## Méthode

- Suite tests/run_tests.gd réussie.
- Référence avec tests/sim_pacing_benchmark.gd. Le script prépare le terrain, peut ajouter des gisements et livre directement des matériaux prélevés dans les stocks.
- Variante audit.log avec les cinq mêmes profils et sans appel à _physically_fund_from_warehouses. Les ouvriers assurent les livraisons. Aucun joueur ne vient débloquer manuellement un chantier. Sur 15 essais, aucune brique ni tablette produite. Deux commandes réalisées par le profil recherche.
- Contrôle sur le plan débutant en appelant _connect_road_l_shape pour l’entrepôt initial avant le premier chantier. Comparaison entre une tentative toutes les 10 secondes et une attente de la fin de chaque chantier, avec ou sans pause du Mastaba jusqu’à 8 minutes.

## Économie

Sur 85 briques, 55 sont au-dessus de la réserve de 30. L’extracteur coûte 4 briques, la pompe est gratuite et l’atelier en coûte 12. Le budget permet de lancer cette chaîne. En construction séquentielle avec Mastaba actif, l’extracteur reçoit seulement 1, 2 et 2 briques sur 4 selon la carte. Il reste 30 briques en stock dans les trois cas. Vérifier en priorité l’affectation des livraisons et la possibilité pour les chantiers essentiels de puiser dans la réserve.

Débits théoriques par minute avant transport et bonus. Un extracteur produit 12,5 argiles, une pompe 12 eaux et un atelier consomme 10 de chaque pour 10 briques. À plein régime, il reste donc 2 eaux par minute pour le scribe, qui peut fabriquer 6,67 rouleaux par minute. Avec une unité de chaque bâtiment et sans stocks préalables, la production simultanée de 10 briques par minute limite les tablettes à 2 par minute. Une deuxième pompe et un deuxième extracteur sont utiles avant de doubler les ateliers de tablettes.

## Recherche

Coûts cumulés par ère pour toutes les technologies du registre chargé en jeu. Les branches facultatives sont incluses.

| Ère | Technologies | Tablettes | Manuscrits | Instruments | Traités | Total |
|---|---:|---:|---:|---:|---:|---:|
| I | 9 | 133 | 0 | 0 | 0 | 133 |
| II | 10 | 325 | 100 | 0 | 0 | 425 |
| III | 11 | 445 | 335 | 200 | 0 | 980 |
| IV | 10 | 609 | 505 | 349 | 148 | 1 611 |

La demande totale triple entre I et II. Mesurer le débit industriel réel au changement d’ère avant de modifier les coûts. Les parties de fin de jeu, les raids et les autres difficultés restent à tester.

## Fiabilité des mesures

Dans les journaux, 1 800 secondes est aussi la valeur par défaut des objectifs non atteints. Utiliser les compteurs finaux pour interpréter les temps. Le test de blocage exige moins de 10 briques en stock, ce qui ignore les parties figées à 30. Le temps mort exclut tout chantier en cours, même sans livraison. Ajouter un suivi de la dernière livraison et du dernier progrès de construction, et afficher les taux de réussite séparément des délais.

## Résultats du contrôle débutant avec entrepôt relié

| Chantiers | Mastaba | Briques sur 1337 / 4242 / 9001 | Technologies |
|---|---|---|---|
| Tentatives toutes les 10 s | Actif | 0 / 0 / 0 | 0 |
| Tentatives toutes les 10 s | Pause initiale | 0 / 0 / 0 | 0 |
| Un à la fois | Actif | 0 / 0 / 0 | 0 |
| Un à la fois | Pause initiale | 121 / 100 / 156 | 0 |

Dans la dernière série, le Mastaba atteint le premier palier sur les trois cartes. À 30 minutes, le scribe a reçu 5/14 et 2/14 briques sur les deux premières cartes. Sur la troisième, le scribe fonctionne mais le chantier des tablettes est à 11/12. Aucun essai ne produit de tablette. Ces résultats concernent le plan automatisé, sans collecte ni transport manuel.

Premier essai conseillé pour l’équilibrage : réserver les 16 premières briques nécessaires à l’extraction et à la fabrication pour ces deux chantiers, puis comparer avec les mêmes cartes. Vérifier également que l’entrepôt est bien relié et que les fondations en attente ne comptent pas plusieurs fois le même stock.

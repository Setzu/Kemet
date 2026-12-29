# Kemet — Audit du gameplay et des technologies

## Décision proposée

Conserver la recherche physique et les quatre ères. Revoir en premier les récompenses et la lisibilité des chaînes. Reporter les changements généraux de prix jusqu’à ce que le rythme soit mesurable. Une recherche intéressante change ce que le joueur peut construire, où il peut s’installer ou comment il résout un problème de débit.

## 1. Les recherches qui ne changent rien immédiatement

Le registre chargé par Godot 4.7.1 contient 47 technologies, 72 bâtiments, 55 objets et 25 recettes enregistrées. Le validateur interne ne signale aucune erreur. Pourtant, 11 technologies sur 47 (23 %) ne portent aucun bonus, déblocage direct ou recette dédiée identifié. Certaines servent de prérequis. Les cinq feuilles signalées ci-dessous n’ouvrent même pas de recherche suivante.

| Recherche | Constat | Décision proposée |
|---|---|---|
| Chadoufs & Bassins | Feuille. Les canaux sont déjà accessibles avec Irrigation primitive. | Étendre de façon visible la zone irrigable. Montrer les nouvelles cases fertiles avant validation. |
| Techniques de levage | Prérequis des Chantiers, sans accélération repérée. | Augmenter la charge livrée aux monuments pour les matériaux lourds. |
| Construction navale | La voilerie et le chantier naval sont retirés du catalogue. | Masquer ce palier tant que les barges ne changent pas le débit. |
| Ports commerciaux | Le port existe dès Navigation primitive. | En faire une amélioration du quai existant avec une seconde place de déchargement. |
| Grands navires du Nil | Feuille. Aucun gain de capacité repéré. | Fusionner avec Ports commerciaux si les deux ne résolvent pas des congestions distinctes. |
| Production de masse | La recette des outils en bronze dépend déjà de Bronze. | Garder les outils de base et proposer une recette par lots contre une consommation accrue de combustible. |
| Chantiers monumentaux | Aucun projet propre. | Lui attribuer l’Obélisque si les matériaux sont disponibles à ce stade, sinon fusionner avec Levage. |
| Ingénierie monumentale | Prérequis d’Architecture sacrée, absente du chemin technologique obligatoire de la Grande Pyramide. | Proposer un avantage facultatif sur les livraisons de chantier ou fusionner avec Chantiers. |
| Construction automatisée | Feuille. Aucun bureau ou plan réutilisable associé. | Retirer de la sélection en attendant une fonction de copie de quartier. |
| Architecture sacrée | Feuille. Obélisque, Temple et Palais dépendent chacun d’autres recherches. | Lui confier le Temple de Rê et afficher ses coûts par phase. |
| Urbanisme impérial | Feuille. Aucun bonus de quartier identifié. | Permettre de densifier un quartier déjà desservi, avec aperçu de la main-d’œuvre gagnée. |

**Coût concret du détour naval.** Après avoir réuni les prérequis externes, les trois recherches au-delà de Navigation primitive coûtent ensemble 140 tablettes, 110 manuscrits, 75 instruments et 20 traités. Le joueur qui veut désengorger sa berge peut donc dépenser quatre types de science sans obtenir de capacité supplémentaire identifiable. C’est la première branche que je simplifierais.

Sources internes — scripts/data/tech_expansion.gd, lignes 33–222, notamment le retrait des ateliers vers 162. scripts/data/industrial_expansion.gd, lignes 223–235 et 434. scripts/ui/tech_tree_panel.gd, vers 779 et 1217.

## 2. Les fiches qui orientent mal les décisions

- **Académies royales.** La fiche annonce l’Académie. La construction vérifie Administration impériale. Il faut encore réunir 30 pierres taillées, 15 pierres polies et 8 lingots d’or. La recherche annoncée coûte 55 tablettes, 45 manuscrits et 30 instruments et reste utile pour Entrepôts IV. Je conserverais l’accès actuel et déplacerais la recette des traités dorés vers Académies royales, sous réserve d’accès à l’or. Cela évite de retarder les premiers traités.
- **Fours avancés.** Le texte promet rendement et vitesse en métallurgie. Le bonus de vitesse de 15 % passe par le multiplicateur commun à la catégorie PRODUCTION. Aucun supplément de quantité par cycle n’y est associé. Choisir un périmètre et le nommer explicitement. Je ciblerais les fonderies pour donner une identité à cette branche.
- **Récompenses invisibles.** Intendance ouvre aussi le moulin et la demeure d’artisan. Outils en cuivre donne accès à l’atelier d’outillage et Ateliers avancés au polissage. Ces bâtiments manquent à la liste affichée par la fiche. Générer les lignes depuis les conditions réelles de construction et de recettes, en distinguant améliorations et monuments.
- **Entrepôts.** Le document de conception promet +100 par entrepôt. La simulation utilise un plafond partagé de base 100 puis 250, 500 et 1 000, hors bonus monumentaux. Conserver cette distinction entre proximité et capacité. Dans l’aperçu de placement, afficher le gain de desserte et le plafond inchangé.

Sources — scripts/core/simulation_engine.gd, lignes 1093–1103, 1671–1677 et 2742–2748. scripts/core/systems/simulation_index.gd, lignes 381–396. scripts/data/industrial_expansion.gd, lignes 189–192 et 440–442. GAME_DESIGN.md, pilier 1.

## 3. Le chemin vers la Grande Pyramide

**La science physique crée de bons choix quand les recettes ont des contreparties.** Le scriptorium de base transforme papyrus, pierre taillée et cuivre en un manuscrit en 10 secondes. Avec Comptabilité, l’encre remplace la pierre et donne deux manuscrits en 9 secondes pour un seul cuivre. À approvisionnement constant, le débit théorique est multiplié par 2,22 et le cuivre par manuscrit est divisé par deux. C’est un modèle à reprendre. Afficher ces comparaisons dans la fiche.

**Les dépendances industrielles sont insuffisamment visibles.** Archives royales demande seulement Logistique dans l’arbre. Le scriptorium exige pourtant de la pierre taillée et sa recette de base du cuivre. De même, l’atelier d’instruments demande des planches et consomme des cordes. Un joueur peut remplir les prérequis de Bronze sans avoir recherché Menuiserie et Tressage. Afficher pour chaque science le premier ingrédient manquant et un lien vers son producteur. Garder la liberté d’anticiper les recherches.

**La défense est imposée à un endroit peu intuitif.** Garde du village est un prérequis de Bronze, donc aussi de la Grande Pyramide, même en mode paisible dans le graphe chargé. Cela impose la recherche, sans imposer de construire une caserne. Retirer cette dépendance et faire dépendre les armes en bronze de la disponibilité de l’armurerie et de l’alliage. Tester une partie paisible sans défense.

**La spécialisation monumentale est peu pertinente pour le bâtisseur.** La Grande Pyramide demande Administration impériale et Festins du pharaon. Par transitivité, les routes royales et les charrettes sont obligatoires, contrairement au levage. Garder la succession physique des monuments. Tester un choix entre une voie logistique rapide et une voie de levage spécialisée, sans ajouter les deux comme obligations cumulatives.

## 4. Ordre des corrections et tests

1. Corriger le couple Académie/Administration, les fiches et les cinq feuilles sans effet. Préserver les identifiants des sauvegardes. Éviter de masquer une recherche encore nécessaire à une autre.
2. Réduire les chaînes navale et monumentale à des paliers jouables. Vérifier avant et après chaque recherche une mesure observable sur le même réseau, par exemple unités livrées en cinq minutes, cases irrigables ou matériaux déposés au chantier.
3. Compléter le validateur avec une comparaison des déblocages affichés et effectifs, un signalement des feuilles sans effet et un contrôle de production des ressources scientifiques depuis le départ.
4. Réparer le simulateur de rythme. Utiliser la position de départ réelle puis faire fonder le Mastaba par le profil simulé. Relancer les cinq profils sur trois graines. Mesurer première recherche, premier manuscrit, premier instrument, première fondation et temps bloqué par ressource. Distinguer une file vide, un choix d’investissement et une pénurie sans solution visible.

## Portée

Audit du registre effectif dans Godot et lecture croisée du moteur, des recettes et de l’interface. Les coûts sont les coûts de base réaffectés au chargement. Les propositions de conception restent à tester. Le benchmark tests/sim_pacing_benchmark.gd échoue ligne 86 en lisant l’origine d’un Mastaba absent, puis ligne 44 sur un résultat incomplet. tests/zero_start.gd contient la même hypothèse. Aucun temps de partie ni jugement sur la durée réelle des ères ne peut être déduit de cet essai. Aucune modification du gameplay.

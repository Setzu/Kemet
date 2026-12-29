# Kemet — Bibliothèque de bruitages pour ElevenLabs

122 prompts pour les actions, le paysage sonore et les 47 bâtiments du jeu. Les descriptions sont en anglais pour être copiées telles quelles. Les déclencheurs et les priorités sont des recommandations de production.

## Première session

Dans [ElevenLabs Sound Effects](https://elevenlabs.io/docs/eleven-creative/playground/sound-effects), colle uniquement la dernière colonne, règle la durée en secondes et active **Loop** uniquement pour les lignes « Boucle ». Commence avec l’influence par défaut. Augmente-la si un autre objet ou une voix parasite apparaît. Réduis-la si les variantes sont trop semblables.

1. Teste d’abord `ui_click`, `step_sand`, `build_place`, `build_done`, `gather_clay` et `amb_nile`. Ils fixent le contraste entre commandes discrètes, gestes proches et fond naturel.
2. **P1** — 30 sons essentiels. Garde une prise de chaque avant de multiplier les variantes. Pour les pas et les routes, privilégie ensuite plusieurs prises.
3. **P2** — Différencie les métiers, les matières et les événements. **P3** — Ajoute les détails rares et les variantes II. En attendant, réutilise le son du niveau I.
4. **Prises** indique le nombre de variantes à conserver, pas le nombre de générations à payer. Écoute les propositions d’une génération avant de relancer. Exporte en WAV si disponible. Exemple de nom : `step_sand_01.wav`, puis `step_sand_02.wav`. Conserve les originaux séparément des fichiers destinés au jeu.

## Direction sonore

Égypte ancienne à ciel ouvert. Bois, fibres, argile, pierre, métal travaillé à la main. Aucun moteur, bip numérique, dialogue ou accompagnement musical. Les retours d’interface doivent être plus secs et plus courts que les sons du monde. Le silence entre les gestes fait partie de l’ambiance.


## Interface et menus

| Lot | Identifiant | Quand le jouer | s | Mode | Prises | Prompt à copier |
|---|---|---|---:|---|---:|---|
| P1 | `ui_click` | Clic, onglet, sélection, inspection | 0.5 | Unique | 3 | One tiny acacia wood peg seating into a snug wooden socket, crisp soft tick, very short decay. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `ui_hover` | Survol des cartes principales | 0.5 | Unique | 2 | One faint dry reed brush flick, airy and almost inaudible, instant stop. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `ui_open` | Ouvrir panneau ou inventaire | 0.8 | Unique | 2 | One stiff papyrus sheet unfolding with a soft fibrous flutter and settling flat. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `ui_close` | Fermer ou revenir | 0.6 | Unique | 1 | A short papyrus roll curling shut with a soft muted tap. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `ui_toggle` | Priorité, filtre, calque, activation | 0.5 | Unique | 2 | A small carved wooden slider moving one notch, soft scrape into a clean click. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `ui_denied` | Action refusée, hors de portée, poche pleine | 0.6 | Unique | 2 | Two quick dull knocks on hollow clay, second weaker and lower, gentle negative feedback. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `ui_confirm` | Confirmation importante | 0.7 | Unique | 1 | A cylinder seal pressed firmly into moist clay and lifted, satisfying compact thump. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `ui_pause` | Pause du jeu ou d’un atelier | 0.6 | Unique | 1 | A wooden brake block catching a turning spindle, quick cushioned stop. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `ui_resume` | Reprise | 0.6 | Unique | 1 | A tensioned wooden catch releasing with one light springy clack. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `ui_speed` | Changer de vitesse | 0.6 | Unique | 1 | A tiny wooden ratchet advancing two teeth in quick succession. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `ui_save` | Sauvegarde réussie | 1.1 | Unique | 1 | A short reed pen flourish on coarse papyrus ending in a tiny inkpot tap. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P3 | `ui_load` | Charger ou commencer une partie | 1.4 | Unique | 1 | A thick rolled papyrus map unfurling across a wooden table, broad rustle settling gently. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P3 | `ui_focus` | Recentrage, minimap, diagnostic | 0.6 | Unique | 1 | One smooth soft slide of a polished stone marker across a wooden map. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |

## Déplacement et collecte manuelle

| Lot | Identifiant | Quand le jouer | s | Mode | Prises | Prompt à copier |
|---|---|---|---:|---|---:|---|
| P1 | `step_sand` | Pas sur sable | 0.6 | Unique | 5 | One single leather sandal footfall on fine dry desert sand, soft granular crunch with a short heel drag. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `step_dirt` | Pas sur route en terre | 0.5 | Unique | 4 | One single worn leather sandal landing on packed dusty earth, firm dry pat with a hint of grit. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `step_paved` | Pas sur voie pavée | 0.5 | Unique | 4 | One single leather sandal footstep on rough limestone paving, compact hard slap and grit. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P3 | `step_royal` | Pas sur voie royale | 0.5 | Unique | 3 | One single thin leather sole striking smooth polished stone, clear light slap, minimal resonance. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P3 | `player_cloth` | Sprint, froissement occasionnel | 0.7 | Unique | 3 | One quick swish of loose woven linen against a small leather pouch. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `gather_water` | Puiser au Nil | 1.6 | Unique | 3 | One earthenware jug dipped into shallow water, quick liquid glug and a few clear drops. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `gather_clay` | Extraire l’argile | 1.1 | Unique | 3 | A single wooden scoop cutting wet river clay and pulling free with thick sticky suction. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `gather_reed` | Couper du papyrus | 0.9 | Unique | 3 | One sharp copper sickle slice through a handful of green reeds, crisp fibrous snap and leafy swish. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `gather_stone` | Tailler le calcaire | 0.9 | Unique | 4 | One stone hammer blow on chalky limestone, blunt crack and a few brittle chips falling. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `gather_ore` | Extraire cuivre, étain ou or | 1 | Unique | 4 | One hard stone pick strike against dense mineral rock, sharp dry crack, faint metallic grain and loose gravel. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `pocket_in` | Objet ramassé ou matériaux récupérés | 0.6 | Unique | 3 | A small solid item dropping into a woven palm fiber pouch, muffled bump and rustle. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `pocket_out` | Transfert manuel vers un bâtiment | 0.8 | Unique | 2 | A short cloth sack slide onto a wooden counter, gentle weighted landing. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `gather_cancel` | Collecte interrompue | 0.5 | Unique | 1 | A short dry tool handle scrape against a leather grip, abrupt release. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |

## Construction, routes et défrichage

| Lot | Identifiant | Quand le jouer | s | Mode | Prises | Prompt à copier |
|---|---|---|---:|---|---:|---|
| P1 | `build_place` | Chantier placé | 0.9 | Unique | 3 | One wooden survey stake driven into dry sand, solid mallet knock with a small gritty puff. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `build_work` | Travail des bâtisseurs | 1.4 | Unique | 4 | Two uneven wooden mallet blows setting a timber joint, second softer, short wood resonance. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `build_done` | Construction terminée | 1.6 | Unique | 2 | A heavy timber lintel seats into an adobe wall with a firm low thunk and a brief satisfying dust fall. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `build_upgrade` | Amélioration terminée | 1.8 | Unique | 2 | A carved limestone coping settles with a solid knock followed by a short bright bronze fitting click. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `build_cancel` | Annuler un chantier ou une amélioration | 0.9 | Unique | 2 | A wooden stake pulled from compact soil with a rope creak and grit sliding back. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `road_dirt` | Poser une route en terre | 0.6 | Unique | 4 | One short broad tamp of compact sandy earth, soft low punch and dry grit. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `road_paved` | Poser des pavés | 0.7 | Unique | 4 | One flat limestone paving block fitted beside another, close stone clack and scrape. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `road_royal` | Améliorer en voie royale | 0.8 | Unique | 3 | A polished heavy stone slab sliding into place with a crisp bronze edge contact. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `remove_building` | Démolir un bâtiment | 2.2 | Unique | 3 | A single heavy mallet impact breaking an adobe wall, timber snaps and a brief cascade of dusty bricks settling. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `remove_road` | Effacer une route | 0.7 | Unique | 3 | A short stone pry and dry crumble of loose paving grit. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `clear_palm` | Abattre un palmier | 1.9 | Unique | 3 | One final copper axe bite into fibrous palm wood, trunk cracking and fronds brushing the ground. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `clear_scrub` | Enlever les broussailles | 0.9 | Unique | 3 | One brittle thorn bush being uprooted, twig snaps and a dry leafy sweep. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `clear_rock` | Briser un rocher | 1.2 | Unique | 3 | One heavy stone splitting down a fault, deep sharp crack and pebbles bouncing on sand. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `clear_ruins` | Déblayer des ruines | 1.5 | Unique | 2 | Several weathered sandstone fragments sliding off each other and settling in dust. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P3 | `clear_bones` | Enlever des ossements | 0.8 | Unique | 2 | A small handful of sun bleached dry bones rattling softly into sand, light hollow clatter. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |

## Logistique et stockage

| Lot | Identifiant | Quand le jouer | s | Mode | Prises | Prompt à copier |
|---|---|---|---:|---|---:|---|
| P1 | `cargo_load` | Charger un porteur ou une charrette | 0.9 | Unique | 3 | A loaded wicker basket lifted with a taut handle creak and a short shuffle of contents. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `cargo_drop` | Livraison générique | 0.9 | Unique | 4 | A loaded reed basket set down on hard ground, soft weighty bump and fibers relaxing. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `cargo_jars` | Livraison d’eau ou de jarres | 0.9 | Unique | 3 | Two full terracotta jars gently touching as they are set down, muted hollow clink and faint slosh. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `cargo_blocks` | Livraison de pierre ou de briques | 1 | Unique | 3 | A small load of rough stone blocks shifted onto a wooden pallet, staggered heavy knocks. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `cargo_metal` | Livraison de lingots ou d’outils | 0.8 | Unique | 3 | Three heavy bronze ingots laid together, compact low metallic clunks without ringing. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `cargo_grain` | Livraison de céréales | 0.9 | Unique | 3 | A sack of dry grain settling on straw with a soft granular rush. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `cargo_wood` | Livraison de bois | 0.9 | Unique | 3 | A bundle of short planks set down, uneven wooden clatter and rope creak. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `cargo_scrolls` | Livraison de rouleaux ou de tissu | 0.7 | Unique | 2 | A tied bundle of papyrus rolls brushing a linen mat with a soft hollow pat. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `cart_roll` | Charrette en mouvement | 9 | Boucle | 2 | Wooden cart wheels rolling steadily on packed earth, irregular axle creaks and subtle load vibration, no hooves. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P3 | `cart_stop` | Arrêt d’une charrette | 1.1 | Unique | 2 | A loaded wooden cart rolling to a stop, short axle groan and cargo settling. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `route_link` | Création d’une liaison logistique | 0.7 | Unique | 1 | A braided cord drawn tight around a wooden peg with a neat dry snap. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P3 | `route_unlink` | Suppression d’une liaison | 0.6 | Unique | 1 | A small rope loop slipping off a peg with a quiet slackening flutter. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |

## Ambiances du monde

| Lot | Identifiant | Quand le jouer | s | Mode | Prises | Prompt à copier |
|---|---|---|---:|---|---:|---|
| P1 | `amb_desert` | Fond général et menu | 24 | Boucle | 2 | Quiet open Egyptian desert air, a soft warm steady breeze with distant fine sand hiss, sparse and spacious, no dramatic gusts. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P1 | `amb_nile` | Rive du Nil | 22 | Boucle | 2 | Gentle broad slow river lapping against a muddy bank, small irregular ripples and soft reed movement, no ocean surf. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `amb_palm` | Palmeraie et oasis | 18 | Boucle | 2 | Dry palm fronds whispering against each other high overhead in a light steady breeze. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `amb_reeds` | Massifs de papyrus | 16 | Boucle | 2 | Dense green papyrus stems brushing in a light breeze with quiet tiny water ticks underneath. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P3 | `amb_birds` | Oiseaux ponctuels près du Nil | 4 | Unique | 4 | One distant small river bird giving a brief natural call across open water, soft and unobtrusive. Isolated natural sound, no music or speech. |
| P2 | `amb_village` | Quartier habité | 22 | Boucle | 2 | Distant ancient settlement activity, faint clay vessel handling, sandals and muted woodworking far away, no crowd voices. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P3 | `amb_industry` | Quartier artisanal dézoomé | 20 | Boucle | 2 | Distant open air craft yard, scattered muffled wood knocks, quiet scraping and low fire hiss with plenty of space. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |

## Bâtiments et métiers

| Lot | Identifiant | Quand le jouer | s | Mode | Prises | Prompt à copier |
|---|---|---|---:|---|---:|---|
| P2 | `water_pump` | Station d’eau | 10 | Boucle | 2 | A wooden shaduf lifting water, soft rope tension and timber pivot creaks followed by water pouring into a stone basin at an unhurried pace. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `clay_extractor` | Argilière | 8 | Boucle | 1 | Slow repeated wooden scoops digging sticky Nile mud, damp suction and heavy clay dropping into wicker. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `reed_harvester` | Récolte de roseaux | 9 | Boucle | 1 | Papyrus stalks cut in uneven handfuls and bundled, light blade swishes and stems brushing. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `limestone_quarry` | Carrière | 10 | Boucle | 2 | Stone wedges hammered into limestone at uneven intervals with deep rock fractures and small chips trickling. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `copper_mine` | Mine de cuivre | 9 | Boucle | 1 | Stone picks striking brittle copper bearing rock, woody handle knocks and loose fragments tumbling down a shallow shaft. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P3 | `tin_mine` | Mine d’étain | 10 | Boucle | 1 | Heavy dull ore breaks and coarse rubble rolling into a timber lined shaft, subdued hollow resonance. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P3 | `gold_mine` | Mine d’or | 10 | Boucle | 1 | Fine gravel shaken over a wooden washing trough with a narrow stream of water and delicate pebble taps. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P3 | `sand_dredger` | Extraction de sable | 9 | Boucle | 1 | A woven scoop dragging through coarse wet sand, rope pulley creaking and sand draining in a gritty stream. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `timber_camp` | Camp de bûcherons | 11 | Boucle | 2 | Spaced copper axe chops into palm trunks, dull woody bites, splinters and occasional leaf rustle. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `fishery` | Pêcherie | 10 | Boucle | 1 | Wet fishing net sliding across wooden planks, small splashes and hollow basket creaks. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `wheat_field` | Blé | 12 | Boucle | 1 | Dry ripe wheat heads whispering together in gentle gusts, sparse sickle cuts. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P3 | `barley_field` | Orge | 12 | Boucle | 1 | Soft barley awns swaying, loose grain trickling briefly onto a woven threshing mat. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P3 | `flax_field` | Lin | 11 | Boucle | 1 | Fine green flax stems brushing together, occasional dry fiber pull and straw rustle. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P3 | `date_grove` | Dattiers | 14 | Boucle | 1 | Date palm leaves softly swaying and occasional ripe dates pattering into a woven basket. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `grain_mill` | Moulin | 9 | Boucle | 1 | Two rough hand turned quern stones grinding grain, low cyclical gritty scrape and kernels cracking. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `bakery` | Boulangerie | 10 | Boucle | 1 | Small clay bread oven softly crackling, faint ember pops and a wooden peel sliding over stone. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P3 | `bakery_t2` | Boulangerie II | 12 | Boucle | 1 | Several hot clay ovens with staggered wooden bread peel scrapes and soft hollow loaves landing on wicker. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `brick_workshop` | Briqueterie | 9 | Boucle | 2 | Wet clay slapped into wooden brick molds, edges scraped clean and molds lifted off straw, irregular measured pace. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P3 | `brick_workshop_t2` | Briqueterie II | 10 | Boucle | 1 | Alternating wooden brick molds tamped in quick pairs over soft clay, low kiln crackle behind. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `brick_kiln` | Four à briques cuites | 11 | Boucle | 1 | Deep contained charcoal draft through a vaulted brick kiln, intermittent ember snaps and dry ceramic ticks. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `mortar_mixer` | Mortier | 8 | Boucle | 1 | A broad wooden paddle folding thick lime mortar in a stone trough, slow sticky scrape and wet churn. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `stone_mason` | Tailleur de pierre | 9 | Boucle | 2 | Controlled mallet taps on a copper chisel shaping limestone, brief pauses and fine chips falling. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P3 | `stone_mason_t2` | Tailleur de pierre II | 11 | Boucle | 1 | Alternating fine chisel taps on dressed stone and a short strained wooden lifting beam creak. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `stone_polisher` | Polissage | 9 | Boucle | 1 | A wet abrasive block rubbed back and forth over granite, soft granular friction and a little water. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `sawmill` | Scierie | 8 | Boucle | 1 | A hand pulled bronze saw cutting dry timber, long alternating rasping strokes and falling sawdust. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `charcoal_burner` | Charbonnière | 12 | Boucle | 1 | Low muffled smoldering under a packed earth mound, occasional muted charcoal cracks and a soft air draw. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `wheelwright` | Charron | 10 | Boucle | 1 | Wooden spokes fitted into a wheel hub with uneven mallet taps and a brief dry rotating creak. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `rope_maker` | Corderie | 8 | Boucle | 1 | Dry flax strands twisting under tension on wooden spindles, soft fibers rubbing and occasional peg clicks. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `loom_workshop` | Tissage | 8 | Boucle | 1 | Hand loom shuttle sliding through taut linen threads, paired wooden clacks and a soft fabric beat. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P3 | `sailmaker` | Voilerie | 10 | Boucle | 1 | Heavy linen sailcloth pulled taut across a table, thick thread drawn through canvas in short strokes. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `copper_smelter` | Fusion du cuivre | 10 | Boucle | 1 | Leather bellows breathing into a copper furnace, warm charcoal roar swelling and receding with tiny sparks. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `bronze_foundry` | Fonderie de bronze | 12 | Boucle | 2 | A deep steady crucible fire with intermittent liquid bronze pours into sand molds, soft hot hiss. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `gold_refinery` | Raffinerie d’or | 10 | Boucle | 1 | A small intense charcoal flame and delicate ceramic crucible contacts with a brief fine molten trickle. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `toolmaker` | Fabrication d’outils | 9 | Boucle | 2 | Short irregular hammer strikes shaping soft copper on a stone anvil, low metallic taps without long ringing. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P3 | `jeweler` | Joaillerie | 9 | Boucle | 1 | Tiny goldsmith hammer taps on thin metal with small stone beads shifting in shallow wooden trays. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `scribe_workshop` | Atelier de papyrus | 10 | Boucle | 2 | Papyrus strips pressed flat on wood, dry sheets turned slowly and a reed pen scratching in short strokes. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P3 | `scribe_workshop_t2` | Atelier de papyrus II | 12 | Boucle | 1 | Overlapping quiet reed pen scratches, a wooden papyrus press closing and finished scrolls rolling on a desk. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `ink_workshop` | Encres | 9 | Boucle | 1 | Granite pestle grinding fine pigment in a stone bowl, occasional ceramic jar taps and a wet stir. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `academy` | Académie royale | 14 | Boucle | 1 | Several soft reed pens scratching asynchronously on papyrus, paper sheets shifting in an airy quiet courtyard. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `house_of_life` | Maison de Vie | 16 | Boucle | 1 | A tranquil limestone library courtyard, very soft pool ripples, papyrus rolls handled nearby and a quiet reed pen. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `warehouse` | Entrepôt | 12 | Boucle | 2 | Busy but restrained storehouse, woven baskets set down, clay jars nudging and sacks sliding across wooden shelves. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P3 | `worker_hut` | Habitation ouvrière | 14 | Boucle | 1 | A tiny household cooking fire with occasional clay bowl movement and soft straw mat rustle. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P3 | `artisan_house` | Maison d’artisan | 14 | Boucle | 1 | A sheltered adobe courtyard, soft linen canopy flutter, gentle ceramic cup handling and palm rustle. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `survey_obelisk` | Début du relevé de terrain | 3 | Unique | 2 | A long measuring cord drawn taut across sand and a polished stone survey marker set down firmly. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `mastaba` | Chantier du mastaba | 12 | Boucle | 1 | Low earth tamping, mud bricks placed by hand and rope lashings tightening in an open quiet worksite. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `step_pyramid` | Chantier de la pyramide à degrés | 13 | Boucle | 1 | Limestone blocks dragged up a timber ramp on sledges, low friction, wooden rollers and distant measured hammer taps. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |
| P2 | `great_pyramid` | Chantier de la Grande Pyramide | 15 | Boucle | 1 | Massive stone sledges moving across damp sand, deep strained ropes, rollers and occasional weighty stone contact. Seamless continuous loop, consistent level, no opening or ending, no music or voices. |

## Recherche, exploration et monuments

| Lot | Identifiant | Quand le jouer | s | Mode | Prises | Prompt à copier |
|---|---|---|---:|---|---:|---|
| P1 | `research_start` | Lancer une recherche | 1 | Unique | 1 | A reed pen dipped into a small ceramic ink pot followed by one decisive writing stroke. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `research_pause` | Suspendre la recherche | 0.7 | Unique | 1 | A reed pen gently laid across a wooden writing palette. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `tech_unlocked` | Technologie acquise | 2 | Unique | 2 | A polished bronze seal tapping a limestone tablet, bright short resonance opening into a soft papyrus flourish. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `sector_found` | Secteur découvert | 2.4 | Unique | 2 | A broad airy desert gust sweeping sand off a stone surface to reveal a crisp final stone click. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `deposit_found` | Découverte d’un gisement | 1.2 | Unique | 1 | A few mineral fragments rolling aside to expose a single clear crystalline stone contact. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `deposit_empty` | Gisement épuisé | 1.6 | Unique | 2 | A small dry rock shelf collapsing inward, descending trickle of gravel fading into quiet sand. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `monument_delivery` | Livraison importante au monument | 1.4 | Unique | 2 | A loaded timber sledge stopping on sand, heavy block settling against limestone. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `monument_tier` | Étape achevée | 3 | Unique | 2 | A colossal dressed limestone block locking into place, deep controlled thud, dust and short open air echo. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `monument_upgrade` | Passage au monument suivant | 4 | Unique | 1 | A heavy stone gate sliding open slowly on wooden rollers with a resonant final stop and falling grit. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P1 | `victory` | Grande Pyramide achevée | 6 | Unique | 1 | A monumental golden capstone settling with a deep stone impact, a broad sweep of desert air and a single luminous bronze resonance fading slowly. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |

## Alertes

| Lot | Identifiant | Quand le jouer | s | Mode | Prises | Prompt à copier |
|---|---|---|---:|---|---:|---|
| P1 | `alert_blocked` | Accès routier absent ou destination introuvable | 0.9 | Unique | 1 | A short wooden latch rattling against a stop twice, restrained and distinct from a menu click. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `alert_stock` | Intrants manquants ou chantier en attente | 1 | Unique | 1 | One light hollow clay bowl tap with an empty dry resonance. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `alert_full` | Sortie ou stockage saturé | 0.8 | Unique | 1 | A wooden crate lid meeting resistance with a short padded double thud. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P2 | `alert_people` | Main-d’œuvre indisponible | 1 | Unique | 1 | A muted palm knock on an adobe door followed by a softer knock. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |
| P3 | `alert_clear` | Blocage résolu | 0.7 | Unique | 1 | A small wooden latch sliding freely into place, soft positive click. Isolated game sound effect, clean onset, natural decay, no background ambience, music or voices. |

## Déclenchement conseillé dans Godot

| Situation | Règle |
|---|---|
| `building_placed`, `building_constructed`, `building_upgraded` | Jouer respectivement `build_place`, `build_done`, `build_upgrade`. Pour une pose instantanée, garder seulement la fin. Ne rien jouer à la restauration d’une sauvegarde. |
| `road_changed`, `decor_cleared` | Choisir le matériau et le geste réel. Pendant un glisser, limiter les impacts à un toutes les 120 ms. Éviter de doubler le son de l’outil et celui de l’action. |
| Pas du joueur | Une prise par appui. Accélérer la cadence au sprint. Éviter deux fois la même prise de suite. Garder les pas des ouvriers secondaires silencieux à distance. |
| Récolte et transfert | Utiliser le geste de la matière au contact, puis `pocket_in` uniquement si la ressource entre dans la poche. Pour les débris récupérés, réutiliser ce dernier son. |
| `resource_delivered` | Un son par chargement visible, choisi par matière. Utiliser `cargo_drop` par défaut. Ne pas sonoriser chaque unité. |
| Ateliers | Les identifiants correspondent aux bâtiments. Lancer la boucle pendant le travail, la couper en pause, à l’arrêt ou à la suppression avec un fondu de 0,4 s. Pour les maisons, utiliser l’occupation. Pour l’obélisque, jouer le son une fois au départ du relevé. |
| Caméra | Commencer avec trois boucles de métiers proches au maximum. N’en garder qu’une par métier. En dézoomant, les remplacer progressivement par le fond de quartier. Garder le Nil localisé et le vent discret. |
| `sector_discovered`, `deposit_tile_depleted` | Un seul signal par découverte ou zone épuisée. Regrouper les cases voisines. Un secteur riche ne doit pas produire une cascade de sons. |
| `tech_unlocked`, `monument_tier_reached`, `monument_upgraded`, `victory_achieved` | Donner la priorité à la victoire, puis au changement de monument, puis à l’étape. Arrêter la boucle du chantier achevé. Éviter un son à chaque mise à jour de progression. |
| Diagnostics | Signaler uniquement un changement durable, jamais chaque recalcul. Regrouper les alertes identiques et prévoir une option pour les couper. |
| Vitesse et pause | Garder les sons à leur hauteur normale même en accéléré. Réduire la fréquence des événements. En pause, conserver les commandes et atténuer le monde. |

## Contrôle avant de retenir une prise

- Écouter chaque boucle sur trois raccords consécutifs. Rejeter les blancs, clics et motifs trop saillants.
- Pour un pas ou une frappe, vérifier qu’il n’y a qu’un geste et aucun silence perceptible au début.
- Comparer les variantes à volume égal. Tester vingt clics et une longue route tracée en continu.
- Tester une zone industrielle dense près du Nil. Les commandes et les alertes doivent rester audibles sans hausser le volume.
- Pour économiser les crédits, réutiliser les sons de matière pour les stocks, les recettes alternatives et les transports. Les quatre étapes d’un même monument partagent une ambiance de chantier.

## Ambiances météo et événements du Nil

Cinq boucles de 12 secondes générées avec ElevenLabs Sound Effects v3, converties en WAV stéréo 48 kHz. Les fichiers sont dans assets/audio/sfx/ambience. Le mixage utilise le bus SFX et les fondus de scripts/view/ambient_audio.gd.

| Fichier | Déclenchement |
|---|---|
| amb_wind_01.wav | Vents favorables |
| amb_storm_01.wav | Tempête de sable |
| amb_flood_01.wav | Montée, crue et décrue, selon la proximité du Nil |
| amb_harvest_01.wav | Récolte exceptionnelle |
| amb_caravan_01.wav | Caravane de passage |

Le test tests/weather_audio_test.gd vérifie la lecture, les transitions de boucle, le retour au calme et la réduction du volume en pause.

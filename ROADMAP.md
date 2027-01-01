# Feuille de route

## Livré

- [x] Correctif des gros téléchargements : moteur 9.5.5, rafraîchissements regroupés, tags hors du thread UI et tests automatisés à 1 500 éléments; validation physique de 1 500 petits MP3 réussie sur Galaxy S24, y compris en arrière-plan et après relance.

- [x] Bouton de téléchargement du serveur sur une ligne dédiée, libellé compact et tests petit écran français/anglais.

- [x] Gestionnaire de téléchargements : préparation sans fenêtre bloquante, téléchargement du serveur entier, transferts en cours en tête, filtres, progression détaillée et compteurs distincts du travail d’indexation.

- [x] Détection des mises à jour Android directement via Google Play, sans manifeste Firebase à maintenir.
- [x] Compatibilité avec la protection automatique Google Play (`minSdk 24`).

- [x] Décodeur logiciel Android pour étendre la compatibilité M4A ALAC et AAC/FLAC sans décodeur système ; initialisation des outils SDK et installation du NDK explicites dans les builds CI.

- [x] Bibliothèque locale, tags, pochettes, favoris, playlists et déduplication SHA-256.
- [x] Lecture mobile en arrière-plan avec commandes système.
- [x] Profils WebDAV/HTTP et import JSON MusicStream/ComicStream sécurisé.
- [x] Navigation distante et téléchargement de morceaux ou dossiers entiers.
- [x] File native persistante avec progression, notifications, pause, reprise et nouvelle tentative.
- [x] Écoute directe d’un fichier distant et import récursif d’un dossier local.
- [x] Affichage distant fiable des tags et pochettes par échantillonnage HTTP.
- [x] Lecture aléatoire et répétition de la file ou du morceau.
- [x] Fondus configurables à la lecture, la pause et la navigation.
- [x] Navigation et import de morceaux ou dossiers depuis un serveur FTP passif.
- [x] Déduplication des téléchargements de dossiers imbriqués, limitation des transferts par serveur et état local complet/partiel/absent des dossiers.
- [x] Suppression individuelle ou globale des téléchargements serveur sans effacer les imports locaux.
- [x] Détection manuelle des nouveaux albums sur les serveurs configurés.
- [x] File de lecture visible et modifiable : lire ensuite, ajouter en fin, sélectionner, réordonner et retirer.
- [x] Volume applicatif persistant et historique des morceaux réellement écoutés.
- [x] Paroles `.lrc` locales et LRCLIB, synchronisées avec la lecture, recherche automatique après accord et traduction à la demande avec cache privé.
- [x] Premier passage de performance pour les grandes bibliothèques et les files de téléchargement volumineuses.
- [x] Badge de disponibilité locale des morceaux dans le navigateur serveur.
- [x] Description et réorganisation manuelle des playlists.
- [x] Choix explicite du thème (système, clair, sombre) persisté.
- [x] Localisation français/anglais avec choix de langue persisté.
- [x] Mesures sur Galaxy S24 : démarrage corrigé (0,7–0,95 s), défilement sans point chaud, import de 40 fichiers (146 Mo) en 2,6 s sans image figée.
- [x] Permission audio demandée avant l’import de dossier et nettoyage des copies orphelines au démarrage.
- [x] Médiathèque de l’appareil comme source distincte, sans copie : 720 morceaux indexés en 17 s sur Galaxy S24.
- [x] Widget d’accueil Android (morceau, pochette, précédent/lecture/suivant), ajoutable depuis Réglages.
- [x] Synchronisation chiffrée de bout en bout via le compte MusicStream/Firestore (favoris, écoutes, playlists, serveurs et positions de livres audio).
- [x] Visualiseur en direct sur la pochette et barres animées dans le widget d’accueil.
- [x] Bouton de diffusion ouvrant le sélecteur de sortie audio Android (Bluetooth, Alexa appairée).
- [x] Passe d’ergonomie : annulation du retrait en playlist, aléatoire depuis la vignette, minuterie de sommeil, reprise de la file au lancement, retours haptiques, gestes et animation de l’écran Lecture, teinte issue de la pochette, recherche sans accents avec historique et playlists.
- [x] Synchronisation PC → téléphone fiabilisée pour les positions de livres audio et historique local détaillé des synchronisations.
- [x] Activation adaptée au compte : confirmation lors de la création de la phrase secrète, saisie unique pour déchiffrer un compte existant.
- [x] Synchronisation optimisée : pas d’écriture distante à vide, relance progressive hors ligne, historique partagé chiffré, compteurs d’écoutes par appareil, horloges logiques et déverrouillage PC par QR protégé.

- [x] Interface PC dédiée (Windows, Linux, macOS) : bibliothèque latérale, accueil, pages d’album, d’artiste et de playlist, tableau triable avec sélection multiple et glisser-déposer, panneau de lecture et lecteur en bas.

## En cours

- [x] PC : bibliothèque en streaming depuis les serveurs, téléchargement à la demande.
- [x] Relais Windows validé avec le vrai serveur : démarrage, titre suivant, déplacement dans le morceau.
- [ ] Valider sous Windows un téléchargement réel puis le retrait de la copie.
- [x] Réduire le délai de démarrage en streaming : débuts de morceaux préparés en mémoire.
- [ ] Vérifier ce gain dans l’app Windows avec le vrai serveur, et le démarrage Android sur téléphone.
- [x] Livre audio M4B de 1 Go en streaming : index de 11 Mo en fin de fichier demandé une seule fois et gardé en mémoire (3 s depuis OVH).
- [ ] Mesurer le démarrage de Dune dans l’app Windows et vérifier que la lecture reprend au signet.
- [ ] Connexion Google sur PC : essai avec un vrai compte.
- [x] Livres audio : reprise selon la pause, retour après minuterie, rappel, marque-pages, visages, lexique, carte, texte suivi.
- [ ] Ces nouveautés : essai en écoute réelle sur PC et téléphone (positions de la carte de Dune approximatives).
- [x] Livre audio : résumé et personnages jusqu’à la position d’écoute.
- [x] Guide de Dune, livres premier et second : 29 portraits et 148 scènes (ComfyUI), en ligne.
- [ ] Guide de Dune : remplacer les scènes ComfyUI restantes par celles de Codex (quota ChatGPT : environ 90 images par 5 h).
- [ ] Guide de Dune : essai sur téléphone (PC : affichage vérifié en 0.1.125).
- [ ] Guides : les produire pour d’autres livres, par API ou autre. Lire le livre en entier avant, et seulement lui : les tomes suivants révèlent la suite.
- [ ] Première synchro d’un appareil : son signet local plus récent remplace celui du compte sans demander.
- [ ] Faire correspondre les pistes en streaming (`remote:`) à la même musique du téléphone pour la synchro.
- [ ] Signaler les morceaux d’une playlist absents de l’appareil : une playlist synchronisée depuis un téléphone s’affiche « 0 morceau » sur PC.

- [ ] Compléter le test des gros téléchargements avec le catalogue réel (fichiers longs/pochettes), une coupure réseau et un arrêt du processus pendant le lot; préserver les données Play.
- [ ] Revue UI petit écran : débordement des commandes Lecture à 320 px repéré; correctif différé pendant la priorité stabilité des téléchargements.

- [ ] Valider le dialogue de mise à jour sur une installation Play avec une version supérieure accessible au compte testeur.

- [ ] Valider les M4A ALAC sur la tablette Android et un téléphone physique ; les autres plateformes conservent leur moteur actuel.

- [ ] Vérifier sur Galaxy S24 la connexion Google/e-mail et la synchro Firestore entre deux appareils.
- [ ] Clé d’envoi Play : keystore créé hors dépôt (`~/.musicstream-keys/`, à sauvegarder), `.aab` signé généré (`flutter build appbundle --release`) ; reste à l’envoyer dans la Play Console et à ajouter l’empreinte SHA-1/SHA-256 de la clé (ou celle de la signature Play) à Firebase.
- [ ] Passe d’ergonomie sur Galaxy S24 (v0.1.65) vérifiée, sauf la recherche avec accents (non saisissable via adb).

## À venir

- [ ] Publication automatique : workflow prêt (`release.yml`), compte de service et secret créés ; reste à l’inviter dans la Play Console (droit « Publier des versions ») et à ajouter le SHA-1 de la clé de signature Play à Firebase.
- [x] Play : déclaration FGS `dataSync` remplie (v0.1.113 importée à la main) ; envoi automatique de nouveau fonctionnel depuis la v0.1.114.


## Différé

- [ ] Égaliseur : attendre une implémentation cohérente Android/iOS. `just_audio 0.10.6` ne fournit actuellement qu’un égaliseur Android; ne pas exposer un réglage sans effet sur iOS.

## Décision ouverte

- Taille APK : `mobile_scanner` embarque ML Kit (~5,3 Mo sur ~31 Mo en arm64). `dev.steenbakker.mobile_scanner.useUnbundled=true` le retirerait, mais le modèle serait téléchargé par Play Services au premier scan QR (échec possible hors ligne ou sans Google).
- Téléchargements massifs (~5 fichiers/s, UI moins fluide pendant la charge) : regrouper l’indexation (plusieurs fichiers puis une seule sauvegarde de l’index) demande de ne supprimer la copie téléchargée qu’après la sauvegarde, pour garder la garantie actuelle de ne perdre aucun fichier.
- Déterminer si HTTP non chiffré doit rester autorisé globalement sur Android ou être limité par une configuration réseau fournie hors dépôt.
- Notification de téléchargement : pendant la mise en file, le compteur du plugin reste sur « 0 / 1 » puis rattrape d’un coup (une tâche WorkManager par fichier ajouté, rafraîchissement limité). Corriger demanderait une notification gérée par l’app au lieu de celle du plugin.
- Confidentialité (audit 2026-10-09), à corriger :
  - identifiants serveur en clair sur disque : `background_downloader` garde l’en-tête `Authorization` de chaque tâche, dans ses enregistrements et dans les préférences natives ;
  - sauvegarde Android automatique active (`allowBackup` absent) : index, historique, serveurs et tâches de téléchargement partent dans la sauvegarde Google, et les valeurs de `flutter_secure_storage` ne se déchiffrent plus après restauration ;
  - HTTP en clair autorisé partout, sans avertissement quand un mot de passe part en clair ;
  - phrase de synchro de 8 caractères minimum ;
  - jeton Google en clair dans `pairings/{id}` : le chiffrer avec la clé du QR et ajouter une TTL Firestore.

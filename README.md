<div align="center">

<img src="assets/logo.png" width="104" alt="Logo LuKZyR">

<img src="assets/banner.svg" width="100%" alt="LuKZyR Optimisation — Performance, maintenance et diagnostic">

[![Windows](https://img.shields.io/badge/Windows-10%20%2F%2011-1688D5?style=flat-square&logo=windows&logoColor=white)](docs/telechargements.md)
[![Version](https://img.shields.io/badge/version-0.2%20b%C3%AAta-8264E8?style=flat-square)](CHANGELOG.md)
[![Build](https://img.shields.io/badge/build-6.14-64748B?style=flat-square)](version.json)
[![PowerShell](https://img.shields.io/badge/PowerShell-5.1-1688D5?style=flat-square)](docs/developpement.md)
[![Validation Windows](https://github.com/LuKZyR/LuKZyR-Optimisation/actions/workflows/validation-windows.yml/badge.svg)](https://github.com/LuKZyR/LuKZyR-Optimisation/actions/workflows/validation-windows.yml)

**Un PC de jeu mieux réglé, entretenu et compris.**

**[Télécharger le ZIP officiel · build 6.14](downloads/LuKZyR-Optimisation-v0.2-beta-build-6.14.zip?raw=true)**

[Installation](#installation-et-mise-à-jour) · [Archives](docs/telechargements.md) · [Fonctionnalités](#fonctionnalités) · [Discord](https://discord.gg/2RrjqvC5vv) · [LuKZyR HUB](https://github.com/LuKZyR/LuKZyR-HUB)

</div>

---

## Présentation

LuKZyR Optimisation est une petite application Windows (PowerShell 5.1 + WinForms, sans
installation) pour régler et entretenir un PC de jeu. L’aperçu indique les actions
sélectionnées et signale les opérations irréversibles, comme la suppression de fichiers.
**« Tout annuler »** restaure les réglages sauvegardés.

> **Statut : v0.2 bêta.** Testée, mais encore sur peu de PC différents. En cas de souci :
> Journal > « Exporter le journal », puis signale-le sur le
> [serveur Discord](https://discord.gg/2RrjqvC5vv) avec le fichier.

| Profils | Maintenance | Diagnostic |
| :--- | :--- | :--- |
| Gaming max, Équilibré, PC portable | Nettoyage, applications, réparation | Matériel, réseau, stockage, rapport système |

## Dernière version

### v0.2 bêta · build 6.14

- Le ZIP portable passe de 911 à 455 ko. Il contient les 21 fichiers nécessaires au lancement, aux outils et aux modes de secours.
- Les tests, les outils de compilation, les images de travail du logo et le mode d’emploi détaillé sont disponibles dans le dépôt GitHub. Le guide BIOS de secours reste consultable hors ligne.
- Le diagnostic du champ de recherche fonctionne aussi depuis le ZIP extrait.

## Aperçu de l’application

<p align="center">
  <img src="docs/accueil.png" width="820" alt="Tableau de bord de LuKZyR Optimisation : barre latérale, score d'optimisation, profils en 1 clic, moniteur en direct">
</p>
<p align="center">
  <img src="docs/performance.png" width="820" alt="Page Performance de LuKZyR Optimisation avec la barre latérale">
</p>
<p align="center">
  <img src="docs/chargement.png" width="600" alt="Écran de chargement de LuKZyR Optimisation">
</p>

## Interface et outils

- **Barre latérale** : logo, recherche (Ctrl+F) dans tous les
  réglages, une icône par section, encadré « Sauvegarde des réglages » avec le bouton
  « Tout annuler » toujours à portée de main.
- **Tableau de bord** : état du PC, **score d'optimisation** sur 100 (calculé
  uniquement avec ce qui est lu sur ton PC, sans rien modifier, détail point par point),
  profils en 1 clic, 4 cartes en direct (processeur, carte graphique, mémoire, disque C:)
  avec courbe, accès rapide.
- **Session de jeu** : ferme les applis inutiles pendant que tu joues (OneDrive, Teams,
  Widgets…) puis les relance à la fin. Rien n'est désinstallé.
- **Espace disque** : ce qui prend de la place (dossiers personnels, jeux Steam,
  temporaires…), en lecture seule.
- **Rapport système** : matériel, pilotes, Windows et réglages appliqués dans un fichier
  HTML + texte sur le Bureau. Rien n'est envoyé.

## Fonctionnalités

- **Optimiser en 1 clic** : profils *Gaming max*, *Équilibré* et *PC portable*
  (conseillé automatiquement si une batterie est détectée). Point de restauration et
  sauvegarde des réglages d'origine avant toute modification.
- **Performance** : Mode Jeu, priorité aux jeux, planification GPU accélérée, souris sans
  accélération, optimisations des jeux en fenêtre, optimisations VRR, plan d'alimentation
  (*Utilisation normale*, conseillé pour Ryzen, ou *Performances élevées*, gain honnête de
  0 à 2 %), mode *Meilleures performances* de Windows 11, carte graphique puissante pour
  les jeux (PC à 2 cartes), hibernation (jamais sur un PC avec batterie),
  transparence, applis de démarrage sans délai, Edge sans préchargement, applis du Store
  en arrière-plan (optionnel).
- **Vérifications (lecture seule)** : fréquence de l'écran, Resizable BAR / Smart Access
  Memory, Radeon Anti-Lag, Ne pas déranger en jeu, indexation de la recherche, effets
  d'animation de Windows, chacune avec un bouton vers le bon réglage.
- **Nettoyage** : fichiers temporaires, caches, assistant de stockage, entretien de
  Windows (WinSxS, **jamais** `/ResetBase`), applications préinstallées, antivirus
  et VPN tiers, télémétrie.
- **Applications** : installation depuis les sources officielles (winget) : Steam, Epic
  Games, Ubisoft Connect, Discord, Spotify, Brave, OBS Studio, 7-Zip, VLC…
- **Système** : applis au démarrage, DNS et partage des mises à jour dans **Réseau**,
  espace disque, TRIM, Optimiser les lecteurs, VBS (avancé), réparation DISM + SFC,
  Restaurer le système.
- **Réparer** : remet à la valeur de Windows les réglages nuisibles laissés par d'autres
  « optimiseurs » (démarrage forcé, fichier d'échange, services utiles coupés, valeurs
  « magiques »…) et propose de désactiver les tâches planifiées d'autres éditeurs
  (décochées par défaut, annulables). Windows Update, Defender et l'Optimisation de la
  distribution sont seulement affichés.
- **Diagnostic (lecture seule)** : dual channel, lien PCIe de la carte graphique, pilote
  chipset AMD, Ryzen X3D, version de Windows pour les Ryzen, jeux sur disque dur, réglage
  conseillé pour un écran FreeSync / G-Sync, avec quoi faire.
- **Matériel** : composants détectés, pilotes officiels, santé des disques, température,
  guide BIOS adapté à la carte mère détectée (rien n'est jamais modifié dans le BIOS).
- Thème clair / sombre, français / anglais, animations douces et économes : un seul
  minuteur qui s'arrête dès que rien ne bouge, pause quand la fenêtre est réduite ou
  inactive, réglage Windows « Effets d'animation » respecté, option « Animations réduites ».

## Ce que LuKZyR Optimisation ne touche jamais

- Windows Defender
- Windows Update (le service d'Optimisation de la distribution n'est jamais désactivé)
- Le Microsoft Store et les composants Xbox
- Les pilotes : aucun pilote n'est supprimé, et l'appli n'installe ni ne fournit aucun
  pilote noyau
- Le BIOS (seulement un guide à lire)

Les valeurs d'origine sont enregistrées dans `C:\ProgramData\Lukzyr\sauvegarde-reglages.json`,
les préférences dans `HKCU\Software\Lukzyr`.

## Installation et mise à jour

1. Télécharge le [ZIP de la v0.2 bêta, build 6.14](downloads/LuKZyR-Optimisation-v0.2-beta-build-6.14.zip?raw=true)
   et **dézippe tout le dossier**.
2. Double-clique sur l'exe à la racine du dossier (ou, en secours, sur le
   fichier .bat « LANCER ») et accepte la demande administrateur.
3. L'exe n'est pas signé : SmartScreen peut afficher un avertissement.
   Vérifie la provenance et l’intégrité du fichier avant de décider de l’exécuter ; ne contourne pas une alerte de sécurité sans en comprendre la cause.

Pour contrôler l’intégrité du ZIP, consulte [les téléchargements et l’empreinte SHA-256](docs/telechargements.md).

L'appli vérifie elle-même s'il existe une nouvelle version (fichier `version.json` de ce
dépôt) et ne se met jamais à jour sans ton accord.

## Développement

Les sources, outils de compilation, tests Windows et archives restent disponibles dans le dépôt. Consulte le [guide de développement et de distribution](docs/developpement.md) et le [mode d’emploi détaillé](LISEZ-MOI.txt).

## Signaler un bug

Un problème ? Rejoins le **[serveur Discord de LuKZyR](https://discord.gg/2RrjqvC5vv)**
(aussi accessible depuis l'appli : **Paramètres > « Signaler un bug (Discord) »**).

- Explique ce que tu faisais quand le problème est arrivé.
- Joins le journal : Journal > « Exporter le journal ».
- Si l'appli ne démarre pas : joins `C:\ProgramData\Lukzyr\plantage-demarrage.txt`
  (ou `erreurs-interface.txt` pour un souci d'affichage).

## Documentation rapide

| Ressource | Contenu |
| :--- | :--- |
| [Mode d’emploi complet](LISEZ-MOI.txt) | Toutes les fonctions et leurs limites |
| [Aperçu des réglages](APERÇU-INTERFACE.txt) | Confirmation et restauration |
| [Guide BIOS](guides/Guide-BIOS.txt) | Aide hors ligne |
| [Archives et intégrité](docs/telechargements.md) | Versions et SHA-256 |
| [Développement](docs/developpement.md) | Compilation, tests et publication |
| [Historique](CHANGELOG.md) | Notes de version |
| [Sécurité](SECURITY.md) | Signalement et précautions |

## Crédits

LuKZyR Optimisation. © 2026 Lukzyr.

# Clé de Lila

Cadeau de Noël 2026 : une clé USB SanDisk 128 Go qui démarre un Ubuntu 26.04 tout prêt (réglages et fichiers conservés), et qui reste une clé normale sous Windows (lecteur **LILA**).

Ce dépôt contient la « recette » de la clé, pas la clé elle-même. La copie de référence de la clé (123 Go) est le fichier `/root/lila/disk.img` dans WSL (Ubuntu-24.04). Chaque écriture sur la vraie clé est relue et comparée à cette copie.

## Organisation de la clé

| Zone | Contenu | Vu par Windows |
|---|---|---|
| Début de la clé (1 Mo) | démarrage « ancien mode » (BIOS/Legacy) : GRUB i386-pc | non |
| Partition 1, FAT32 « UBUNTU » (7 Go) | Ubuntu, menu « Bienvenue Lila » (UEFI et BIOS) | oui |
| Partition 2, exFAT « LILA » (75 Go) | fichiers de Lila, « Démarrer sur Ubuntu.exe », LISEZ-MOI, mémo | oui |
| Zone cachée (32 Go, hors partitions) | la mémoire d'Ubuntu : logiciels, réglages, fichiers | non (jamais de « formater ? ») |
| Dernier secteur | marque « LILA-ATTEMPT » posée par le .exe, effacée par Ubuntu au démarrage | non |

## Dossiers

- `build/` : scripts de fabrication et de mise à jour (numérotés dans l'ordre où ils ont servi), `build/assets/` : fichiers installés (menu, textes, programme Windows, réglages Ubuntu).
- `lila/` : contenu du lecteur LILA tel qu'il est sur la clé.
- `captest/` : test de capacité et de vitesse de la clé.

## Mettre la clé à jour

1. Modifier la copie de référence dans WSL (scripts de `build/`), la tester dans le PC virtuel (`06_vm.sh`, `15_vm_check.sh`…).
2. Écrire sur la clé depuis Windows, en administrateur : `19_sync_persist.py DOSSIER 1` (zone cachée seulement) ou `19_sync_persist.py DOSSIER 1 lock` avec `24_plan_full.py` (tout sauf LILA ; les lecteurs sont verrouillés pendant l'écriture, sans message « formater »).
3. Si Windows propose quand même de **formater** pendant une écriture : toujours **Annuler**.

Chaque démarrage d'Ubuntu modifie la zone cachée (et fait disparaître le message de bienvenue) : la remettre à neuf avec `19_sync_persist.py` avant d'offrir la clé, en ajoutant le dernier Mo (`30_add_tail.py`) pour effacer une éventuelle marque de démarrage.

## Compatibilité testée

| PC | Démarrage | Résultat |
|---|---|---|
| Lenovo Legion (BIOS Insyde, UEFI) | « Démarrer sur Ubuntu.exe » | OK, direct (après : partition de démarrage en premier) |
| PC fixe MSI B250I Gaming Pro AC (BIOS AMI 2017, Legacy+UEFI) | « Démarrer sur Ubuntu.exe » | OK (après : clé hybride UEFI + BIOS) |
| PC fixe de Pierre | « Démarrer sur Ubuntu.exe » | OK (après : marque de démarrage propre à chaque PC) |
| Lenovo ThinkPad T16 Gen 5 (Secured-core) | — | bloqué par le Secure Boot du fabricant : le .exe explique l'option du BIOS à activer |
| PC virtuel QEMU : UEFI + Secure Boot (OVMF), BIOS (SeaBIOS) | — | OK |

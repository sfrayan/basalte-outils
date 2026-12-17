# Déployer une modification

Le code de référence vit sur le PC du fondateur, dans un dépôt git local. On ne modifie jamais les kits directement sur le PC de l'IA.

1. Modifier dans le dépôt de référence, puis `git commit`.
2. `deploiement\deploiement.ps1` compare le dépôt avec les kits du PC de l'IA (`kit-lab`, `salle`, `kit-employe`) et liste ce qui diffère.
3. `deploiement.ps1 -Appliquer` copie ce qui a changé, après avoir sauvegardé les fichiers remplacés, et note le déploiement dans `kit-lab\DEPLOIEMENT.txt`.
4. Selon ce qui a changé : `basalte.py ames` + `refresh-prompts` (âmes), relance de la Salle (`schtasks /End` puis `/Run`), relance de la passerelle au calme.

Ce script suppose la disposition du dépôt de référence (`lab/`, `lab/salle/`, `employe/` à la racine). Dans les dépôts publics, ces dossiers s'appellent `ruche/`, `salle/` et `historique/v1-employe/` : adapte les chemins en haut du script si tu t'en sers tel quel.

# Piloter le PC de l'IA à distance

Le PC de l'IA n'a ni écran branché en permanence ni clavier : on le pilote depuis le PC du fondateur.

## SSH (le terminal)
- `acces/ouvrir-acces.ps1`, lancé en administrateur sur le PC de l'IA (avec `lancer-en-admin.cmd`), installe le serveur OpenSSH de Windows, refuse les mots de passe, n'autorise que la clé du PC du fondateur, et limite le pare-feu au réseau local.
- Depuis l'autre PC : `ssh pc-nvidia` (alias dans `~/.ssh/config`, clé sans phrase).
- Piège : en SSH, `USERDOMAIN` vaut WORKGROUP, et ce qu'on lance tourne en session 0 (sans écran). Pour la passerelle de Hermes, passer par sa tâche planifiée.

## RustDesk (l'écran)
RustDesk en accès direct sur le réseau local (port 21118), pour voir l'écran ou ouvrir la session après un redémarrage. Le mot de passe est choisi par le fondateur.

## Le portable
`acces/inventaire-portable.ps1` fait un relevé en lecture seule d'une autre machine (carte, mémoire, disques, logiciels utiles), à lancer dessus.

## Job Hunter pour les agents
`acces/autoriser-ruche-jobhunter.ps1` donne aux agents une lecture seule de Job Hunter : le fondateur tape son code, Job Hunter rend un jeton d'appareil, copié sur le PC de l'IA. Pour retirer l'accès : supprimer ce jeton.

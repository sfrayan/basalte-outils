# Basalte Outils : tout ce qui tient le reste debout

Les scripts PowerShell qui préparent, relient, sauvegardent et mettent à jour les PC de Basalte.

## Ce qu'il y a dedans

| Fichier | Ce qu'il fait |
|---|---|
| `installer-hermes.ps1` | Installe Hermes, l'agent qui fait tourner la Ruche, relié à Ollama |
| `installer-atomic-chat.ps1` | L'ancien essai avec Atomic Chat (abandonné le 15/12, gardé pour l'histoire) |
| `acces/ouvrir-acces.ps1` | Ouvre SSH par clé sur le PC de l'IA, réseau local seulement, mot de passe refusé |
| `acces/inventaire-portable.ps1` | Relevé en lecture seule d'un portable (carte, mémoire, disques) |
| `acces/autoriser-ruche-jobhunter.ps1` | Donne aux agents une lecture seule de Job Hunter : tu tapes ton code, seul un jeton part |
| `acces/lancer-en-admin.cmd` | Lance un script en administrateur |
| `optimiser/` | Diagnostic et réglages d'Ollama pour une carte NVIDIA |
| `sauvegarde/sauvegarde-basalte.ps1` | Sauvegarde hebdomadaire vers un autre disque (archives + copie git), 8 gardées, jamais les `.env` |
| `sauvegarde/distant.ps1` | La partie qui tourne sur le PC de l'IA pendant la sauvegarde |
| `sauvegarde/verifier-sauvegarde.ps1` | Vérifie qu'une sauvegarde se restaure vraiment |
| `sauvegarde/RESTAURER.md` | La procédure pour tout remettre en place |
| `deploiement.ps1` | Compare le code de référence avec le PC de l'IA ; avec `-Appliquer`, copie ce qui a changé en gardant les anciennes versions, et le note dans `DEPLOIEMENT.txt` |

## Comment on travaille

```mermaid
flowchart LR
  R[Code de référence<br/>sur PC-AMD, git] -->|deploiement.ps1 -Appliquer| K[Kits sur PC-NVIDIA<br/>kit-lab, salle, kit-employe]
  K -->|sauvegarde chaque semaine| D[(Autre disque<br/>D:\Sauvegardes\Basalte)]
  R -->|bundle git| D
```

- On ne modifie jamais les kits directement sur le PC de l'IA : on modifie la référence, on l'enregistre avec git, puis on déploie.
- La sauvegarde se lance tous les jours à 12 h 30 mais ne travaille que si la dernière a 7 jours ou plus.
- Le PC de l'IA se pilote depuis l'autre PC par `ssh` (clé sans mot de passe) et par RustDesk, sur le réseau local seulement.

## Pièges connus

- En SSH, `USERDOMAIN` vaut WORKGROUP et casse `hermes gateway install` : mettre `$env:USERDOMAIN=$env:COMPUTERNAME` avant.
- Une passerelle Hermes lancée depuis SSH tourne en session 0 et ne voit pas l'écran : la lancer par sa tâche planifiée.
- Les notifications Windows ne marchent qu'avec `powershell.exe` 5.1, pas avec `pwsh` 7.

Aucun mot de passe, aucune clé et aucun token ne sont dans le dépôt : chaque script te les demande ou les lit sur ton PC. Les adresses dans les fichiers sont des exemples : `192.168.1.10` = le PC de l'IA (PC-NVIDIA), `192.168.1.20` = le second PC (PC-AMD). Remplace-les par les tiennes.

## Les autres parties de Basalte

| Dépôt | Ce que c'est |
|---|---|
| [basalte](https://github.com/sfrayan/basalte) | La carte de tout le projet : schéma, historique, par où commencer |
| [basalte-lab](https://github.com/sfrayan/basalte-lab) | La Ruche : 9 agents Hermes, chacun son bot Discord |
| [basalte-salle](https://github.com/sfrayan/basalte-salle) | La Salle : réunions vocales avec les agents sur Discord |
| [basalte-cluster](https://github.com/sfrayan/basalte-cluster) | Le contrôleur d'IA : relais, page de contrôle, secours, mode jeu, fusion des 2 cartes |
| [basalte-atelier](https://github.com/sfrayan/basalte-atelier) | L'Atelier : le poste de travail pour suivre et piloter les agents |
| [basalte-outils](https://github.com/sfrayan/basalte-outils) | Les outils autour : accès à distance, installation, sauvegarde, déploiement |
| [jobhunter](https://github.com/sfrayan/jobhunter) | Job Hunter : l'appli de recherche d'emploi, projet à part |

## Licence

MIT

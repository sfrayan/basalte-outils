![Basalte Outils](assets/banniere.png)

<p align="center"><img alt="Licence MIT" src="https://img.shields.io/badge/licence-MIT-386BFF"> <img alt="Windows" src="https://img.shields.io/badge/Windows-10%20%7C%2011-00D9FF"> <img alt="PowerShell" src="https://img.shields.io/badge/PowerShell-5.1%2B-386BFF"></p>

<p align="center"><b>Tout ce qui tient le reste debout : installer Hermes, piloter le PC de l'IA à distance, le régler, le sauvegarder, et y déployer les changements.</b></p>

---

## Sommaire
- [La boîte à outils](#la-boîte-à-outils)
- [Ce qu'il y a dans le dépôt](#ce-quil-y-a-dans-le-dépôt)
- [Le cycle de vie](#le-cycle-de-vie)
- [Documentation](#documentation)

## La boîte à outils

| | Dossier | À quoi ça sert |
|---|---|---|
| 📦 | `installation/` | Installer Hermes Agent et le brancher sur Ollama |
| 🔑 | `acces/` | Ouvrir SSH par clé (réseau local seulement), relever une machine, donner aux agents l'accès en lecture à Job Hunter |
| 🚀 | `optimiser/` | Diagnostic de la carte graphique et d'Ollama, réglages conseillés |
| 💾 | `sauvegarde/` | Sauvegarde hebdomadaire du PC de l'IA vers l'autre PC, et vérification par une vraie restauration |
| 📤 | `deploiement/` | Copier les changements du code de référence vers le PC de l'IA, avec copie de sécurité |
| 🕰️ | `historique/` | Les scripts abandonnés, gardés pour l'histoire |

## Ce qu'il y a dans le dépôt

```
basalte-outils/
├── installation/installer-hermes.ps1
├── acces/
│   ├── ouvrir-acces.ps1              serveur SSH, clé seulement, réseau local
│   ├── lancer-en-admin.cmd           le lance en administrateur
│   ├── inventaire-portable.ps1       relevé en lecture seule d'une machine
│   └── autoriser-ruche-jobhunter.ps1 jeton de lecture de Job Hunter pour les agents
├── optimiser/
│   ├── pc-nvidia-optimiser.ps1       diagnostic et réglages d'Ollama
│   └── lancer-diagnostic-ia.cmd
├── sauvegarde/
│   ├── sauvegarde-basalte.ps1        tâche hebdomadaire (lancée sur le second PC)
│   ├── distant.ps1                   ce qui s'exécute sur le PC de l'IA
│   └── verifier-sauvegarde.ps1       restaure dans un dossier d'essai et compare
├── deploiement/deploiement.ps1
├── historique/installer-atomic-chat.ps1
├── docs/
└── assets/
```

## Le cycle de vie

```mermaid
flowchart LR
  I[installer-hermes.ps1] --> A[ouvrir-acces.ps1]
  A --> O[pc-nvidia-optimiser.ps1]
  O --> R[Ruche, Salle, Cluster, Atelier]
  R --> D[deploiement.ps1<br/>à chaque changement]
  R --> S[sauvegarde-basalte.ps1<br/>chaque semaine]
  S --> V[verifier-sauvegarde.ps1]
  V -. panne .-> RE[docs/restaurer.md]
```

## Documentation

| Page | Contenu |
|---|---|
| [Installer Hermes et Ollama](docs/installation-hermes.md) | Le contexte de 64K, les réglages d'Ollama sur 12 Go |
| [Accès à distance](docs/acces-a-distance.md) | SSH, RustDesk, les pièges de la session 0 |
| [La sauvegarde](docs/sauvegarde.md) | Ce qui est sauvegardé, où, combien de temps |
| [Restaurer](docs/restaurer.md) | Remonter le PC de l'IA après une panne |
| [Déployer](docs/deploiement.md) | Du code de référence au PC de l'IA |

> Ces scripts sont écrits pour Windows et pour la maison du fondateur : lis-les et adapte les chemins avant de les lancer. Ils ne contiennent ni token, ni mot de passe, ni adresse réelle.

## Les autres parties de Basalte

| | Dépôt | Ce que c'est |
|---|---|---|
| 🗺️ | [basalte](https://github.com/sfrayan/basalte) | La carte du projet : architecture, matériel, historique |
| 🐝 | [basalte-lab](https://github.com/sfrayan/basalte-lab) | La Ruche : 9 agents Hermes sur Discord |
| 🎙️ | [basalte-salle](https://github.com/sfrayan/basalte-salle) | Les réunions vocales avec les agents |
| ⚡ | [basalte-cluster](https://github.com/sfrayan/basalte-cluster) | Le contrôleur d'IA à deux PC |
| 🛠️ | [basalte-atelier](https://github.com/sfrayan/basalte-atelier) | Le poste de travail pour suivre et piloter les agents |
| 🧰 | [basalte-outils](https://github.com/sfrayan/basalte-outils) | Installation, accès, sauvegarde, déploiement |
| 💼 | [jobhunter](https://github.com/sfrayan/jobhunter) | Job Hunter, l'appli de recherche d'emploi (projet à part) |

## Licence

[MIT](LICENSE)

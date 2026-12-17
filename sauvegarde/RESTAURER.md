# Sauvegarde et restauration de Basalte

## Ce qui tourne tout seul

La tâche planifiée **`Basalte_Sauvegarde`**, sur PC-AMD, passe chaque jour à 12 h 30. Si PC-AMD était éteint à cette heure-là, elle passe dès qu'il est rallumé. Elle ne sauvegarde que si la dernière sauvegarde réussie a 7 jours ou plus. Si PC-NVIDIA est éteint ce jour-là, elle réessaie le lendemain.

À chaque sauvegarde :

1. `distant.ps1` est envoyé sur PC-NVIDIA et lancé. Il copie Basalte, sans secrets et sans les poids des modèles, puis en fait une archive dans `~\sauvegardes\hebdo-basalte-*.zip`. PC-NVIDIA garde les 2 dernières.
2. L'archive est rapatriée dans `D:\Sauvegardes\Basalte\hebdo\pc-nvidia-basalte-*.zip`, et son empreinte SHA-256 est comparée à celle calculée sur PC-NVIDIA.
3. Un paquet git du dépôt des kits, avec tout son historique, est écrit à côté : `depot-kits-*.bundle`.
4. `verifier-sauvegarde.ps1` vérifie que les deux se restaurent. Une sauvegarde qui ne passe pas cette vérification est retirée ; elle ne compte pas comme réussie.
5. D: garde les 8 dernières de chaque sorte. Les sauvegardes faites à la main, rangées directement dans `D:\Sauvegardes\Basalte`, ne sont jamais touchées.

Chaque passage qui sauvegarde, ou qui échoue, ajoute une ligne dans `D:\Sauvegardes\Basalte\hebdo\journal.txt`. **C'est le journal qui fait foi** : le « dernier résultat » affiché par le Planificateur de tâches reste toujours 0.

Une notification Windows prévient :

- tout de suite, pour une vraie panne (archive impossible, transfert abîmé, vérification ratée) ;
- quand aucune sauvegarde n'a réussi depuis 9 jours parce que PC-NVIDIA était éteint ;
- quand un fichier semble contenir un token Discord. Le journal donne alors le chemin du fichier, jamais son contenu.

Pour sauvegarder tout de suite :

```powershell
powershell -ExecutionPolicy Bypass -File "$HOME\Documents\jobhunter\pc-nvidia\sauvegarde\sauvegarde-basalte.ps1" -Forcer
```

## Ce que contient l'archive

| Dossier de l'archive | Contenu |
|---|---|
| `hermes\<profil>\` | Pour Nestor (`default`) et les 8 autres profils : `SOUL.md`, `config.yaml`, `profile.yaml`, `cua-manifest.yaml` (Talos), l'état de la passerelle, les dossiers `cron`, `memories`, `scripts`, `plans`, `workspace`, `hooks`, `backups`, et les bases `state.db`, `kanban.db`, `projects.db` copiées avec l'outil de sauvegarde de SQLite (cohérentes même si Hermes tourne) |
| `kit-lab\`, `kit-employe\`, `salle\` | Les kits tels que déployés, plus ce qui est propre à PC-NVIDIA (`etat-discord.json`, `invitations.txt`, réglages de la Salle). Sans venv ni modèle Whisper |
| `Employe\` | Le bureau des agents : notes, offres, rapports, journal |
| `systeme\` | Les tâches planifiées `Hermes_*` et `Basalte_*` (XML), les variables `OLLAMA_*`, la liste des modèles et leurs Modelfiles, la version de Hermes |
| `EMPREINTES.txt` | L'empreinte SHA-256 de chaque fichier |

**Jamais dans l'archive :** les `.env` (tokens des bots et clés), `auth.json`, les clés, les poids des modèles, les environnements Python, les journaux. Il faut donc les refaire, voir plus bas.

## Vérifier une sauvegarde

```powershell
powershell -ExecutionPolicy Bypass -File "$HOME\Documents\jobhunter\pc-nvidia\sauvegarde\verifier-sauvegarde.ps1"
```

Sans paramètre, le script vérifie la dernière sauvegarde. On peut aussi lui donner `-Archive <zip> -Paquet <bundle>`. Il extrait dans un dossier temporaire, qu'il efface à la fin, puis contrôle :

- chaque fichier par rapport à son empreinte ;
- l'intégrité des bases SQLite ;
- la présence des pièces indispensables ;
- l'absence de fichier de secrets ;
- le clonage du paquet git.

Il ne touche à rien d'autre.

## Restaurer

Règles :

- Toujours faire une sauvegarde de l'état actuel avant de restaurer (`-Forcer`).
- Restaurer pièce par pièce, seulement ce qui est abîmé.
- Extraire l'archive dans un dossier à part, jamais directement par-dessus `%LOCALAPPDATA%\hermes`.

### Les kits

```powershell
git clone D:\Sauvegardes\Basalte\hebdo\depot-kits-<date>.bundle "$HOME\Documents\jobhunter\pc-nvidia-restaure"
```

Ensuite, depuis le dépôt restauré, `deploiement.ps1` compare et `deploiement.ps1 -Appliquer` remet les kits sur PC-NVIDIA.

### Un fichier, une âme, une tâche planifiée Hermes

Extraire l'archive sur PC-AMD, puis recopier le seul fichier voulu à sa place sur PC-NVIDIA avec `scp`. Les âmes peuvent aussi être refaites avec `basalte.py ames`. Hermes relit `SOUL.md` après `hermes -p <profil> sessions refresh-prompts`.

### Un profil Hermes entier, ou ses bases

Les bases sont ouvertes tant que la passerelle tourne. Il faut donc l'arrêter avant de les remplacer :

1. Sur PC-NVIDIA : `Stop-ScheduledTask -TaskName Hermes_Gateway`, puis vérifier qu'aucun processus de la passerelle ne reste.
2. Mettre de côté les fichiers actuels du profil (renommer, ne pas supprimer).
3. Recopier depuis l'archive : `hermes\<profil>\` vers `%LOCALAPPDATA%\hermes\profiles\<profil>\`. Pour Nestor, c'est `%LOCALAPPDATA%\hermes\`.
4. `Start-ScheduledTask -TaskName Hermes_Gateway`, puis `hermes cron doctor` et `hermes -p <profil> cron list`.

Le `.env` du profil n'est pas dans l'archive : celui en place reste valable.

### Le bureau des agents

Recopier `Employe\` de l'archive vers `~\Employe` sur PC-NVIDIA. Mettre d'abord de côté le bureau actuel.

### Les tâches planifiées de PC-NVIDIA

```powershell
Register-ScheduledTask -TaskName Hermes_Gateway -Xml (Get-Content .\systeme\tache-Hermes_Gateway.xml -Raw)
```

Même chose pour `Basalte_Salle`.

### PC-NVIDIA reconstruit de zéro

Cette procédure n'a pas été rejouée ; elle découle de ce que contient l'archive.

1. Installer Ollama et remettre les variables de `systeme\ollama-variables.txt`.
2. Retélécharger les modèles par leur nom (`systeme\ollama-liste.txt`). Recréer les modèles maison avec leurs Modelfiles (`ollama create <nom> -f systeme\modelfile-<nom>.txt`) ; leur ligne `FROM` peut demander le modèle de base d'abord.
3. Installer Hermes (`installer-hermes.ps1`, version notée dans `systeme\hermes-version.txt`), puis recréer les profils avec `monter-ruche.ps1`.
4. Remettre les profils depuis l'archive, comme plus haut.
5. Remettre les kits avec `deploiement.ps1 -Appliquer`, puis la Salle (son venv et son modèle Whisper se réinstallent avec son kit).
6. **Tokens des bots :** les régénérer sur le portail des développeurs Discord. Le fondateur les colle lui-même avec `ajouter-tokens.ps1`. Personne d'autre ne les voit.
7. Réenregistrer les tâches planifiées, puis vérifier : `hermes cron doctor`, une réponse de chaque agent sur Discord, une réunion dans la Salle.

## Fichiers

- `sauvegarde-basalte.ps1` : la sauvegarde, lancée par la tâche (PC-AMD).
- `distant.ps1` : la partie qui tourne sur PC-NVIDIA, envoyée à chaque passage, puis effacée.
- `verifier-sauvegarde.ps1` : le contrôle de restauration.

La tâche `Basalte_Sauvegarde` tourne sous ton compte, seulement quand ta session est ouverte : aucun mot de passe n'est enregistré. Pour la supprimer : `Unregister-ScheduledTask -TaskName Basalte_Sauvegarde`.

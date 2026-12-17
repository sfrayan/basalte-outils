# La sauvegarde

```mermaid
flowchart LR
  T[Tâche Basalte_Sauvegarde<br/>tous les jours à 12 h 30] --> Q{Dernière sauvegarde<br/>de 7 jours ou plus ?}
  Q -- non --> F[Rien à faire]
  Q -- oui --> D[distant.ps1 envoyé au PC de l'IA]
  D --> A[Archive du PC de l'IA<br/>sans secrets ni poids des modèles]
  A --> C[Rapatriée sur le 2e disque<br/>empreinte vérifiée]
  C --> B[Bundle git du code de référence]
  B --> V[verifier-sauvegarde.ps1 : on restaure pour de vrai]
```

- Les archives et le bundle vont dans `D:\Sauvegardes\Basalte\hebdo` ; les 8 dernières sont gardées.
- Les fichiers `.env` (tokens) ne sont **jamais** sauvegardés : ils se recollent avec `ajouter-tokens.ps1`.
- Le journal fait foi : lancé sans fenêtre, le Planificateur affiche toujours 0.
- Pour vérifier un bundle git, il faut le cloner (`git bundle verify` exige un dépôt).
- La procédure complète de restauration est dans `restaurer.md`.

Le contrôleur fait aussi une sauvegarde quotidienne plus légère (voir [basalte-cluster](https://github.com/sfrayan/basalte-cluster)).

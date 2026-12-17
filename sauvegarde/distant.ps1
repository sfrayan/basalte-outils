# Partie de la sauvegarde de Basalte qui tourne SUR PC-NVIDIA (R-03).
# Envoyée et lancée chaque semaine par sauvegarde-basalte.ps1, depuis PC-AMD. Peut aussi se lancer à la main.
# Ne modifie rien de Basalte : copie, archive dans ~\sauvegardes, puis supprime sa copie de travail.
# Jamais dans l'archive : .env (tokens), auth.json, clés, poids des modèles, venv, modèle Whisper, journaux.
# Dernière ligne écrite :
#   ARCHIVE|<nom du zip>|<SHA-256 du zip>|<nombre de fichiers>|<octets>|<fichiers à vérifier, séparés par ;>
param([int]$GarderIci = 2)
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$env:USERDOMAIN = $env:COMPUTERNAME
$horo = Get-Date -Format "yyyyMMdd-HHmm"
$racine = "$HOME\sauvegardes"
$dest = "$racine\hebdo-basalte-$horo"
$zip = "$dest.zip"
$h = "$env:LOCALAPPDATA\hermes"
$py = (Get-ChildItem "$h\tools" -Directory -Filter "python-*" | Select-Object -First 1).FullName + "\python.exe"

# Programmes externes : leurs messages sur la sortie d'erreur ne doivent pas tout arrêter ; on juge sur le code de retour.
function Natif([scriptblock]$bloc) {
  $avant = $ErrorActionPreference; $ErrorActionPreference = "Continue"
  try { & $bloc 2>$null } finally { $ErrorActionPreference = $avant }
}

function Copier-Base($src, $dst) {
  # Copie cohérente d'une base SQLite ouverte : API de sauvegarde de SQLite, source ouverte en lecture seule.
  if (-not (Test-Path $src)) { return }
  Natif { & $py -c "import sqlite3,sys; s=sqlite3.connect('file:'+sys.argv[1]+'?mode=ro', uri=True); d=sqlite3.connect(sys.argv[2]); s.backup(d); d.close(); s.close()" $src $dst } | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "Copie de la base $src impossible" }
}

function Copier-Dossier($src, $dst) {
  # Copie récursive, fichiers cachés compris, sans caches, environnements Python, modèles ni secrets.
  if (-not (Test-Path $src)) { return }
  Get-ChildItem $src -Recurse -File -Force |
    Where-Object { $_.FullName -notmatch '\\(venv|\.venv|modeles|__pycache__|node_modules)\\' -and $_.Name -notmatch '(?i)^\.env|\.env$|auth\.json$|\.pem$|\.key$|\.log$' } |
    ForEach-Object {
      $cible = Join-Path $dst $_.FullName.Substring($src.Length + 1)
      New-Item -ItemType Directory -Force (Split-Path $cible) | Out-Null
      Copy-Item -LiteralPath $_.FullName -Destination $cible -Force
    }
}

try {
  New-Item -ItemType Directory -Force $dest | Out-Null

  # 1. Hermes : la racine (Nestor) et les 8 profils
  $profils = @(@{ n = "default"; d = $h }) + (Get-ChildItem "$h\profiles" -Directory | ForEach-Object { @{ n = $_.Name; d = $_.FullName } })
  foreach ($p in $profils) {
    $o = "$dest\hermes\$($p.n)"
    New-Item -ItemType Directory -Force $o | Out-Null
    Get-ChildItem $p.d -File -Force | Where-Object { $_.Name -match '^(SOUL.*\.md|config\.yaml|profile\.yaml|cua-manifest\.yaml|channel_directory\.json|gateway_state\.json|spawn-ledger\.json)$' } |
      Copy-Item -Destination $o
    foreach ($dir in "cron", "memories", "scripts", "plans", "workspace", "hooks", "backups") { Copier-Dossier "$($p.d)\$dir" "$o\$dir" }
    foreach ($db in "state.db", "kanban.db", "projects.db") { Copier-Base "$($p.d)\$db" "$o\$db" }
  }
  Get-ChildItem "$h\skills" -Directory -Recurse -Depth 1 -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName.Replace($h, "") } |
    Set-Content "$dest\hermes\liste-competences.txt" -Encoding UTF8

  # 2. Kits déployés, Salle, bureau des agents
  foreach ($d in "kit-lab", "kit-employe", "salle", "Employe") { Copier-Dossier "$HOME\$d" "$dest\$d" }

  # 3. De quoi reconstruire : tâches planifiées, réglages et liste des modèles d'Ollama, version de Hermes
  New-Item -ItemType Directory -Force "$dest\systeme" | Out-Null
  Get-ScheduledTask | Where-Object { $_.TaskName -match '^(Hermes|Basalte)' } | ForEach-Object {
    Export-ScheduledTask -TaskName $_.TaskName -TaskPath $_.TaskPath | Set-Content "$dest\systeme\tache-$($_.TaskName).xml" -Encoding Unicode
  }
  [Environment]::GetEnvironmentVariables("User").GetEnumerator() | Where-Object { $_.Key -like "OLLAMA*" } |
    ForEach-Object { "$($_.Key)=$($_.Value)" } | Set-Content "$dest\systeme\ollama-variables.txt" -Encoding UTF8
  $liste = @(Natif { ollama list })
  $liste | Set-Content "$dest\systeme\ollama-liste.txt" -Encoding UTF8
  foreach ($m in ($liste | Select-Object -Skip 1 | ForEach-Object { ($_ -split '\s+')[0] } | Where-Object { $_ })) {
    Natif { ollama show $m --modelfile } | Set-Content ("$dest\systeme\modelfile-" + ($m -replace '[:/\\]', '_') + ".txt") -Encoding UTF8
  }
  Natif { hermes --version } | Set-Content "$dest\systeme\hermes-version.txt" -Encoding UTF8

  # 4. Contrôle : aucun fichier de secrets ; ce qui ressemble à un token Discord est signalé (chemin seulement, jamais le contenu)
  $fuite = Get-ChildItem $dest -Recurse -File -Force | Where-Object { $_.Name -match '(?i)^\.env|\.env$|auth\.json$|\.pem$|\.key$' }
  if ($fuite) { throw "Fichier de secrets dans la copie : $($fuite.Name -join ', ')" }
  $aVerifier = @(Get-ChildItem $dest -Recurse -File -Force | Where-Object { $_.Length -lt 200MB } |
    Select-String -Pattern '[MN][A-Za-z0-9_-]{23,27}\.[A-Za-z0-9_-]{6}\.[A-Za-z0-9_-]{27,40}' -List -ErrorAction SilentlyContinue |
    ForEach-Object { $_.Path.Substring($dest.Length + 1) })

  # 5. Empreintes de chaque fichier, archive, ménage des anciennes archives de PC-NVIDIA
  $fichiers = @(Get-ChildItem $dest -Recurse -File -Force)
  $fichiers | ForEach-Object { "{0}  {1}" -f (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash, $_.FullName.Substring($dest.Length + 1) } |
    Set-Content "$dest\EMPREINTES.txt" -Encoding UTF8
  # Chemins notés avec « / » dans l'archive, lisibles par tous les outils (CreateFromDirectory mettrait des « \ »).
  Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
  $archive = [IO.Compression.ZipFile]::Open($zip, [IO.Compression.ZipArchiveMode]::Create)
  try {
    foreach ($f in Get-ChildItem $dest -Recurse -File -Force) {
      [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $f.FullName, $f.FullName.Substring($dest.Length + 1).Replace('\', '/'),
        [IO.Compression.CompressionLevel]::Optimal) | Out-Null
    }
  }
  finally { $archive.Dispose() }
  Get-ChildItem $racine -File -Filter "hebdo-basalte-*.zip" | Sort-Object Name -Descending | Select-Object -Skip $GarderIci | Remove-Item -Force
  "ARCHIVE|{0}|{1}|{2}|{3}|{4}" -f (Split-Path $zip -Leaf), (Get-FileHash $zip -Algorithm SHA256).Hash, $fichiers.Count, (Get-Item $zip).Length, ($aVerifier -join ';')
}
catch {
  if (Test-Path $zip) { Remove-Item $zip -Force }
  throw
}
finally {
  if (Test-Path $dest) { Remove-Item $dest -Recurse -Force }
}

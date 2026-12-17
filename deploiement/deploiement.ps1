# Déploiement des kits de Basalte Lab, de ce dépôt (PC-AMD) vers PC-NVIDIA.
#   powershell -ExecutionPolicy Bypass -File deploiement.ps1              compare seulement, ne modifie rien
#   powershell -ExecutionPolicy Bypass -File deploiement.ps1 -Appliquer   copie ce qui diffère, après sauvegarde
#
# Correspondances : lab\ -> ~\kit-lab (sauf lab\salle) ; lab\salle\ -> ~\salle ; employe\ -> ~\kit-employe.
# Seuls les fichiers suivis par git sont déployés, et seulement depuis un dépôt sans modification en attente :
# chaque fichier déployé correspond donc à un commit, noté dans ~\kit-lab\DEPLOIEMENT.txt.
# Ce qui est propre à PC-NVIDIA (état Discord, .env, venv, modèles, journaux) n'est ni comparé ni touché,
# et rien n'est jamais supprimé là-bas.
param([switch]$Appliquer, [string]$Hote = "pc-nvidia")
$ErrorActionPreference = "Stop"
$ici = Split-Path -Parent $MyInvocation.MyCommand.Path
$exclus = '(^|\\)(venv|\.venv|modeles|__pycache__)\\|\.(log|pyc|env)$|\.log\.\d+$|^(etat-discord\.json|invitations\.txt|DEPLOIEMENT\.txt|journal-preparation\.txt)$'
$racines = @(@{ n = "kit-lab"; local = "lab"; sauf = '^salle\\' }, @{ n = "salle"; local = "lab\salle"; sauf = '^$' },
             @{ n = "kit-employe"; local = "employe"; sauf = '^$' })

# ssh et scp écrivent des avertissements sur la sortie d'erreur : on les ignore et on juge sur le code de retour.
function Lancer-Natif([scriptblock]$bloc) {
    $avant = $ErrorActionPreference; $ErrorActionPreference = "Continue"
    try { $sortie = & $bloc 2>$null; return @{ sortie = $sortie; code = $LASTEXITCODE } } finally { $ErrorActionPreference = $avant }
}

function Lancer-Distant([string]$script) {
    $code = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($script))
    $r = Lancer-Natif { ssh -o BatchMode=yes $Hote "powershell -NoProfile -EncodedCommand $code" }
    if ($r.code -ne 0) { throw "PC-NVIDIA ne répond pas par SSH, ou la commande a échoué." }
    return $r.sortie
}

function Comparer {
    $distant = @'
foreach ($c in @(@{ n = "kit-lab"; d = "$HOME\kit-lab" }, @{ n = "salle"; d = "$HOME\salle" }, @{ n = "kit-employe"; d = "$HOME\kit-employe" })) {
  if (-not (Test-Path $c.d)) { continue }
  Get-ChildItem $c.d -Recurse -File | ForEach-Object {
    $rel = $_.FullName.Substring($c.d.Length + 1)
    if ($rel -notmatch '__EXCLUS__') { "{0}|{1}|{2}" -f $c.n, $rel, (Get-FileHash $_.FullName -Algorithm SHA256).Hash }
  }
}
'@ -replace '__EXCLUS__', $exclus
    $la = @{}
    foreach ($l in (Lancer-Distant $distant)) { $n, $rel, $h = $l -split '\|', 3; $la["$n|$rel"] = $h }

    $ici_ = @{}
    $suivis = git -C $ici ls-files -- lab employe
    foreach ($c in $racines) {
        $prefixe = ($c.local -replace '\\', '/') + "/"
        foreach ($f in $suivis) {
            if (-not $f.StartsWith($prefixe)) { continue }
            $rel = $f.Substring($prefixe.Length) -replace '/', '\'
            if ($rel -match $c.sauf -or $rel -match $exclus) { continue }
            $ici_["$($c.n)|$rel"] = (Get-FileHash (Join-Path $ici $f) -Algorithm SHA256).Hash
        }
    }
    $r = [ordered]@{ ok = 0; diff = @(); ici = @(); la = @(); local = $ici_ }
    foreach ($k in $ici_.Keys) { if (-not $la.ContainsKey($k)) { $r.ici += $k } elseif ($la[$k] -ne $ici_[$k]) { $r.diff += $k } else { $r.ok++ } }
    foreach ($k in $la.Keys) { if (-not $ici_.ContainsKey($k)) { $r.la += $k } }
    return $r
}

function Afficher($r) {
    "Identiques : $($r.ok)"
    if ($r.diff) { "Différents ($($r.diff.Count)) :"; $r.diff | Sort-Object | ForEach-Object { "  " + ($_ -replace '\|', '\') } }
    if ($r.ici) { "Seulement dans le dépôt ($($r.ici.Count)) :"; $r.ici | Sort-Object | ForEach-Object { "  " + ($_ -replace '\|', '\') } }
    if ($r.la) { "Seulement sur PC-NVIDIA, laissés tels quels ($($r.la.Count)) :"; $r.la | Sort-Object | ForEach-Object { "  " + ($_ -replace '\|', '\') } }
    if (-not ($r.diff -or $r.ici)) { "PC-NVIDIA a tous les fichiers du dépôt, à l'identique." }
}

$commit = git -C $ici log -1 --format="%h %s"
$enAttente = @(git -C $ici status --porcelain)
"Dépôt : $commit" + $(if ($enAttente.Count) { "  ($($enAttente.Count) modification(s) non enregistrée(s))" } else { "" })
$r = Comparer
Afficher $r
if (-not $Appliquer) { return }

$aCopier = @($r.diff) + @($r.ici)
if (-not $aCopier.Count) { "Rien à déployer."; return }
if ($enAttente.Count) { throw "Déploiement refusé : enregistrez d'abord les modifications (git commit), pour que chaque fichier déployé corresponde à un commit." }

$horodatage = Get-Date -Format "yyyyMMdd-HHmmss"
$hash = git -C $ici rev-parse --short HEAD
""
"Déploiement du commit $hash : $($aCopier.Count) fichier(s)."
# 1. Sur PC-NVIDIA : sauvegarde des fichiers qui vont être remplacés, et dossiers manquants
$lignes = @("`$sauv = `"`$HOME\sauvegardes\avant-deploiement-$horodatage`"")
foreach ($k in $aCopier) {
    $n, $rel = $k -split '\|', 2
    $cible = "`$HOME\$n\$rel"
    $lignes += "New-Item -ItemType Directory -Force (Split-Path `"$cible`") | Out-Null"
    if ($r.diff -contains $k) {
        $lignes += "New-Item -ItemType Directory -Force (Split-Path `"`$sauv\$n\$rel`") | Out-Null; Copy-Item `"$cible`" `"`$sauv\$n\$rel`""
    }
}
$lignes += "if (Test-Path `$sauv) { `$sauv }"
$sauvegarde = Lancer-Distant ($lignes -join "`n")
if ($sauvegarde) { "Anciennes versions gardées sur PC-NVIDIA dans $sauvegarde" }
# 2. Copie
foreach ($k in $aCopier) {
    $n, $rel = $k -split '\|', 2
    $source = Join-Path $ici ((($racines | Where-Object { $_.n -eq $n }).local) + "\" + $rel)
    $dest = "${Hote}:$n/$($rel -replace '\\', '/')"
    if ((Lancer-Natif { scp -q -o BatchMode=yes "$source" "$dest" }).code -ne 0) { throw "Copie échouée : $n\$rel" }
    "  copié : $n\$rel"
}
# 3. Trace du déploiement
$trace = "$(Get-Date -Format 'dd/MM/yyyy HH:mm') commit $hash : " + (($aCopier | ForEach-Object { $_ -replace '\|', '\' }) -join ", ")
$trace64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($trace))
Lancer-Distant "Add-Content -Encoding UTF8 `"`$HOME\kit-lab\DEPLOIEMENT.txt`" ([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('$trace64')))" | Out-Null
""
"Vérification après copie :"
Afficher (Comparer)
""
$noms = $aCopier -join " "
if ($noms -match 'kit-lab\|(ame-commune\.md|roles\\|equipe\.json)') { "À faire : basalte.py ames, puis hermes -p <profil> sessions refresh-prompts pour les profils concernés." }
if ($noms -match '(^| )salle\|') { "À faire, hors réunion : redémarrer la Salle (schtasks /End puis /Run /TN Basalte_Salle)." }
if ($noms -match 'kit-lab\|basalte\.py') { "Si les tâches ont changé : basalte.py taches." }

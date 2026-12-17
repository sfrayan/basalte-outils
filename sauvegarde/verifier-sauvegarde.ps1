# Vérifie qu'une sauvegarde de Basalte se restaure, sans rien toucher d'autre que son dossier temporaire.
#   powershell -ExecutionPolicy Bypass -File verifier-sauvegarde.ps1                      la dernière de D:\Sauvegardes\Basalte\hebdo
#   powershell -ExecutionPolicy Bypass -File verifier-sauvegarde.ps1 -Archive <zip> -Paquet <bundle>
# Contrôles : extraction complète ; chaque fichier identique à son empreinte (EMPREINTES.txt) ; bases SQLite intègres ;
# pièces indispensables présentes ; paquet git valide, qui se clone et redonne les fichiers des kits.
param([string]$Archive, [string]$Paquet, [string]$Dossier = "D:\Sauvegardes\Basalte\hebdo")
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [Text.Encoding]::UTF8
if (-not $Archive) { $Archive = (Get-ChildItem $Dossier -File -Filter "pc-nvidia-basalte-*.zip" | Sort-Object Name -Descending | Select-Object -First 1).FullName }
if (-not $Paquet) { $Paquet = (Get-ChildItem $Dossier -File -Filter "depot-kits-*.bundle" | Sort-Object Name -Descending | Select-Object -First 1).FullName }
if (-not $Archive -or -not (Test-Path $Archive)) { Write-Output "Aucune archive à vérifier."; exit 1 }

$tmp = Join-Path $env:TEMP ("verif-basalte-" + [guid]::NewGuid().ToString("N").Substring(0, 8))
$problemes = New-Object System.Collections.Generic.List[string]
function Natif([scriptblock]$bloc) {
    $avant = $ErrorActionPreference; $ErrorActionPreference = "Continue"
    try { $s = & $bloc 2>&1 | ForEach-Object { "$_" }; return @{ sortie = $s; code = $LASTEXITCODE } } finally { $ErrorActionPreference = $avant }
}

try {
    # 1. Extraction et empreintes
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $x = Join-Path $tmp "archive"
    [IO.Compression.ZipFile]::ExtractToDirectory($Archive, $x)
    $lignes = Get-Content (Join-Path $x "EMPREINTES.txt") -Encoding UTF8 | Where-Object { $_ }
    $bons = 0
    foreach ($l in $lignes) {
        $h, $rel = $l -split '  ', 2
        $f = Join-Path $x $rel
        if (-not (Test-Path -LiteralPath $f)) { $problemes.Add("absent : $rel"); continue }
        if ((Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash -ne $h) { $problemes.Add("différent : $rel"); continue }
        $bons++
    }
    Write-Output ("Archive {0} : {1} fichiers sur {2} identiques à leur empreinte" -f (Split-Path $Archive -Leaf), $bons, $lignes.Count)

    # 2. Pièces indispensables
    $profils = @(Get-ChildItem (Join-Path $x "hermes") -Directory).Count
    if ($profils -lt 9) { $problemes.Add("seulement $profils profils Hermes (9 attendus)") }
    foreach ($p in "hermes\default\SOUL.md", "hermes\default\config.yaml", "hermes\default\cron\jobs.json", "hermes\chercheur\cron\jobs.json",
                   "kit-lab\basalte.py", "salle", "Employe\notes", "systeme\tache-Hermes_Gateway.xml", "systeme\tache-Basalte_Salle.xml", "systeme\ollama-liste.txt") {
        if (-not (Test-Path (Join-Path $x $p))) { $problemes.Add("manque : $p") }
    }
    $secrets = Get-ChildItem $x -Recurse -File -Force | Where-Object { $_.Name -match '(?i)^\.env|\.env$|auth\.json$|\.pem$|\.key$' }
    if ($secrets) { $problemes.Add("fichier de secrets présent : $($secrets.Name -join ', ')") }
    Write-Output "Profils Hermes : $profils"

    # 3. Bases SQLite
    $py = @("$HOME\.jobhunter\venv\Scripts\python.exe", (Get-Command python -ErrorAction SilentlyContinue).Source) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    $bases = @(Get-ChildItem $x -Recurse -File -Filter "*.db")
    if ($py) {
        $okBases = 0
        foreach ($b in $bases) {
            $r = Natif { & $py -c "import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute('pragma integrity_check').fetchone()[0])" $b.FullName }
            if ($r.code -eq 0 -and ($r.sortie -join "") -eq "ok") { $okBases++ } else { $problemes.Add("base abîmée : $($b.FullName.Substring($x.Length + 1))") }
        }
        Write-Output ("Bases SQLite intègres : {0} sur {1}" -f $okBases, $bases.Count)
    } else { Write-Output "Bases SQLite : pas de Python ici, contrôle sauté" }

    # 4. Paquet git du dépôt des kits
    if ($Paquet -and (Test-Path $Paquet)) {
        # « git bundle verify » exige d'être dans un dépôt : on clone le paquet, puis on contrôle le clone.
        $c = Join-Path $tmp "depot"
        $r = Natif { git clone -q $Paquet $c }
        if ($r.code -ne 0) { $problemes.Add("le paquet git ne se clone pas") }
        else {
            if ((Natif { git -C $c fsck --no-progress }).code -ne 0) { $problemes.Add("le dépôt cloné du paquet git est abîmé (git fsck)") }
            $n = (Natif { git -C $c ls-files }).sortie.Count
            if ($n -lt 50 -or -not (Test-Path (Join-Path $c "lab\basalte.py"))) { $problemes.Add("le paquet git ne redonne pas les kits ($n fichiers)") }
            Write-Output ("Paquet {0} : se clone, {1} fichiers suivis, dernier commit {2}" -f (Split-Path $Paquet -Leaf), $n, ((Natif { git -C $c log --oneline -1 }).sortie -join ""))
        }
    } else { $problemes.Add("aucun paquet git à vérifier") }
}
catch { $problemes.Add("erreur : $($_.Exception.Message)") }
finally { if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue } }

if ($problemes.Count) { $problemes | ForEach-Object { Write-Output "PROBLÈME  $_" }; exit 1 }
Write-Output "Restauration vérifiée : tout est là et intact."
exit 0

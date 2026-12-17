# Sauvegarde hebdomadaire de Basalte (R-03). Tourne sur PC-AMD, lancée chaque jour par la tâche « Basalte_Sauvegarde ».
#   powershell -ExecutionPolicy Bypass -File sauvegarde-basalte.ps1           sauvegarde si la dernière a 7 jours ou plus
#   powershell -ExecutionPolicy Bypass -File sauvegarde-basalte.ps1 -Forcer   sauvegarde tout de suite
#
# 1. Lance distant.ps1 sur PC-NVIDIA : archive de Basalte sans secrets ni poids de modèles.
# 2. Rapatrie l'archive dans D:\Sauvegardes\Basalte\hebdo et vérifie son empreinte.
# 3. Ajoute un paquet git (bundle) du dépôt des kits, avec tout son historique.
# 4. Vérifie que les deux se restaurent (verifier-sauvegarde.ps1), puis garde les 8 dernières de chaque sorte.
# Les sauvegardes faites à la main, dans D:\Sauvegardes\Basalte, ne sont jamais touchées.
# Journal : D:\Sauvegardes\Basalte\hebdo\journal.txt. Notification Windows si rien n'a réussi depuis 9 jours,
# ou tout de suite pour une autre panne que « PC-NVIDIA éteint ». Le « dernier résultat » affiché par le
# Planificateur de tâches reste 0 (la console masquée ne transmet pas le code) : le journal fait foi.
param([switch]$Forcer, [int]$Garder = 8, [int]$JoursEntre = 7, [int]$JoursAlerte = 9, [string]$Hote = "pc-nvidia",
      [string]$Dossier = "D:\Sauvegardes\Basalte\hebdo")
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$ici = Split-Path -Parent $MyInvocation.MyCommand.Path
$depot = Split-Path -Parent $ici
$journal = Join-Path $Dossier "journal.txt"

function Noter([string]$texte) {
    $ligne = "{0}  {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm"), $texte
    Add-Content -Path $journal -Value $ligne -Encoding UTF8
    Write-Output $ligne
}

function Avertir([string]$texte) {
    # Notification Windows, sans donnée personnelle. Silencieuse si Windows la refuse.
    try {
        [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
        $xml = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent([Windows.UI.Notifications.ToastTemplateType]::ToastText02)
        $t = $xml.GetElementsByTagName("text")
        $t.Item(0).AppendChild($xml.CreateTextNode("Sauvegarde de Basalte")) | Out-Null
        $t.Item(1).AppendChild($xml.CreateTextNode($texte)) | Out-Null
        $appli = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
        [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($appli).Show([Windows.UI.Notifications.ToastNotification]::new($xml))
    } catch { }
}

# ssh, scp et git écrivent des avertissements sur la sortie d'erreur : on juge sur le code de retour.
function Lancer-Natif([scriptblock]$bloc) {
    $avant = $ErrorActionPreference; $ErrorActionPreference = "Continue"
    try { $sortie = & $bloc 2>&1 | ForEach-Object { "$_" }; return @{ sortie = $sortie; code = $LASTEXITCODE } }
    finally { $ErrorActionPreference = $avant }
}

function Derniere-Reussie {
    Get-ChildItem $Dossier -File -Filter "pc-nvidia-basalte-*.zip" -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1
}

New-Item -ItemType Directory -Force $Dossier | Out-Null
$derniere = Derniere-Reussie
$age = if ($derniere) { ((Get-Date) - $derniere.LastWriteTime).TotalDays } else { 999 }
if (-not $Forcer -and $age -lt $JoursEntre) { exit 0 }

$horo = Get-Date -Format "yyyyMMdd-HHmm"
$distant = "sauvegarde-basalte-distant.ps1"
$zipIci = $null; $paquet = $null
try {
    # 1. Archive sur PC-NVIDIA
    $r = Lancer-Natif { ssh -o BatchMode=yes -o ConnectTimeout=15 $Hote "exit 0" }
    if ($r.code -ne 0) { throw [System.Net.WebException]::new("PC-NVIDIA injoignable (éteint, ou SSH arrêté)") }
    $r = Lancer-Natif { scp -q -o BatchMode=yes (Join-Path $ici "distant.ps1") "${Hote}:$distant" }
    if ($r.code -ne 0) { throw "Envoi du script sur PC-NVIDIA impossible" }
    $r = Lancer-Natif { ssh -o BatchMode=yes $Hote "powershell -NoProfile -ExecutionPolicy Bypass -File `$HOME\$distant; `$c = `$LASTEXITCODE; Remove-Item `$HOME\$distant -Force; exit `$c" }
    $ligne = @($r.sortie | Where-Object { $_ -like "ARCHIVE|*" }) | Select-Object -Last 1
    if ($r.code -ne 0 -or -not $ligne) {
        $erreur = ($r.sortie | Where-Object { $_ -and $_ -notmatch '(?i)post-quantum|store now|openssh\.com/pq' } | Select-Object -Last 3) -join " / "
        throw "L'archive n'a pas pu être faite sur PC-NVIDIA : $erreur"
    }
    $null, $nom, $empreinte, $nb, $octets, $aVerifier = $ligne -split '\|', 6

    # 2. Rapatriement et vérification de l'empreinte
    $zipIci = Join-Path $Dossier "pc-nvidia-basalte-$horo.zip"
    $r = Lancer-Natif { scp -q -o BatchMode=yes "${Hote}:sauvegardes/$nom" $zipIci }
    if ($r.code -ne 0 -or -not (Test-Path $zipIci)) { throw "Rapatriement de l'archive impossible" }
    if ((Get-FileHash $zipIci -Algorithm SHA256).Hash -ne $empreinte) { Remove-Item $zipIci -Force; throw "Archive abîmée pendant le transfert (empreinte différente)" }

    # 3. Paquet git du dépôt des kits
    $paquet = Join-Path $Dossier "depot-kits-$horo.bundle"
    $r = Lancer-Natif { git -C $depot bundle create $paquet --all }
    if ($r.code -ne 0) { throw "Paquet git du dépôt impossible" }

    # 4. Vérification de restauration, puis ménage
    $v = Lancer-Natif { powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $ici "verifier-sauvegarde.ps1") -Archive $zipIci -Paquet $paquet }
    if ($v.code -ne 0) { throw "La vérification de restauration a échoué : $(($v.sortie | Select-Object -Last 3) -join ' / ')" }
    foreach ($motif in "pc-nvidia-basalte-*.zip", "depot-kits-*.bundle") {
        Get-ChildItem $Dossier -File -Filter $motif | Sort-Object Name -Descending | Select-Object -Skip $Garder | Remove-Item -Force
    }
    $mo = "{0:N1} Mo" -f ((Get-Item $zipIci).Length / 1MB)
    Noter "OK  $(Split-Path $zipIci -Leaf) ($nb fichiers, $mo) et $(Split-Path $paquet -Leaf), restauration vérifiée"
    if ($aVerifier) {
        Noter "    À vérifier : ce qui ressemble à un token Discord dans $($aVerifier -replace ';', ', ')"
        Avertir "Sauvegarde faite, mais un fichier semble contenir un token. Voir le journal sur D:."
    }
    exit 0
}
catch {
    # Une sauvegarde non vérifiée ne doit pas compter comme réussie : ses fichiers sont retirés, la tâche réessaiera demain.
    foreach ($f in $zipIci, $paquet) { if ($f -and (Test-Path $f)) { Remove-Item $f -Force } }
    $injoignable = $_.Exception -is [System.Net.WebException]
    Noter "ÉCHEC  $($_.Exception.Message)"
    if (-not $injoignable) { Avertir "Échec : $($_.Exception.Message)" }
    elseif ($age -ge $JoursAlerte) { Avertir ("Aucune sauvegarde depuis {0} jours : PC-NVIDIA était éteint ou injoignable." -f [math]::Floor($age)) }
    exit 1
}

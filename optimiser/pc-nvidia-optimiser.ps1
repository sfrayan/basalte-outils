# Job Hunter : diagnostic et réglages de PC-NVIDIA pour l'IA locale (Ollama).
# À lancer SUR PC-NVIDIA : copiez ce fichier et lancer-diagnostic-ia.cmd dans un même dossier, puis double-cliquez sur le .cmd.
# Partie 1 : lit l'état du PC, ne change rien. Partie 2 : propose des réglages, un par un, et attend votre « o ».
# Aucun téléchargement, aucun modèle supprimé, aucun réglage hors de votre compte Windows sauf le mode d'alimentation.

$ErrorActionPreference = 'SilentlyContinue'
$rapport = Join-Path ([Environment]::GetFolderPath('Desktop')) 'diagnostic-ia.txt'
$lignes = New-Object System.Collections.Generic.List[string]
function Ajouter-Note($t) { $lignes.Add([string]$t); Write-Host $t }
function Demander-Accord($q) { (Read-Host "$q (o/n)") -match '^[oOyY]' }
function Lire-Reglage($n) {
  $u = [Environment]::GetEnvironmentVariable($n, 'User'); $m = [Environment]::GetEnvironmentVariable($n, 'Machine')
  if ($u) { "$u (votre compte)" } elseif ($m) { "$m (tout le PC)" } else { 'non défini' }
}

Ajouter-Note "=== Diagnostic de PC-NVIDIA, $(Get-Date -Format 'dd/MM/yyyy HH:mm')"

Ajouter-Note '--- Carte graphique'
if (Get-Command nvidia-smi) {
  nvidia-smi --query-gpu=name,driver_version,memory.total,memory.used,temperature.gpu,power.draw,power.limit,pcie.link.gen.current,pcie.link.width.current --format=csv | ForEach-Object { Ajouter-Note "  $_" }
  Ajouter-Note '  Programmes de calcul sur la carte :'
  nvidia-smi --query-compute-apps=process_name,used_memory --format=csv,noheader | ForEach-Object { Ajouter-Note "    $_" }
} else { Ajouter-Note '  nvidia-smi introuvable : le pilote NVIDIA est à vérifier.' }

$os = Get-CimInstance Win32_OperatingSystem
$barrettes = @(Get-CimInstance Win32_PhysicalMemory)
$tableaux = @(Get-CimInstance Win32_PhysicalMemoryArray)
$slots = ($tableaux | Measure-Object MemoryDevices -Sum).Sum
$maxKo = ($tableaux | ForEach-Object { if ($_.MaxCapacityEx) { $_.MaxCapacityEx } else { $_.MaxCapacity } } | Measure-Object -Sum).Sum
$types = @{ 20 = 'DDR'; 21 = 'DDR2'; 24 = 'DDR3'; 26 = 'DDR4'; 34 = 'DDR5' }
Ajouter-Note ("--- Mémoire vive : {0} Go au total, {1} Go libres" -f [math]::Round($os.TotalVisibleMemorySize / 1MB, 1), [math]::Round($os.FreePhysicalMemory / 1MB, 1))
Ajouter-Note ("  Emplacements : {0}, occupés : {1}, maximum annoncé par la carte mère : {2} Go" -f $slots, $barrettes.Count, [math]::Round($maxKo / 1MB))
foreach ($b in $barrettes) {
  Ajouter-Note ("  Barrette {0} : {1} Go, {2}, {3} MHz, {4} {5}" -f "$($b.BankLabel) $($b.DeviceLocator)".Trim(), ($b.Capacity / 1GB), $types[[int]$b.SMBIOSMemoryType], $b.ConfiguredClockSpeed, $b.Manufacturer, "$($b.PartNumber)".Trim())
}

$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
Ajouter-Note ("--- Processeur : {0}, {1} cœurs, {2} fils" -f "$($cpu.Name)".Trim(), $cpu.NumberOfCores, $cpu.NumberOfLogicalProcessors)
$cm = Get-CimInstance Win32_BaseBoard
Ajouter-Note "--- Carte mère : $($cm.Manufacturer) $($cm.Product)"
Ajouter-Note "--- Mode d'alimentation : $((powercfg /getactivescheme) -join ' ')"
$hags = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name HwSchMode).HwSchMode
Ajouter-Note "--- Planification GPU matérielle : $(switch ($hags) { 2 { 'activée' } 1 { 'désactivée' } default { 'réglage par défaut' } })"
Get-CimInstance Win32_PageFileUsage | ForEach-Object { Ajouter-Note "--- Fichier d'échange : $($_.Name), $($_.AllocatedBaseSize) Mo alloués, $($_.CurrentUsage) Mo utilisés" }

$dossier = if ($env:OLLAMA_MODELS) { $env:OLLAMA_MODELS } else { Join-Path $env:USERPROFILE '.ollama\models' }
Ajouter-Note "--- Modèles Ollama : $dossier"
$lettre = (Get-Item $dossier).PSDrive.Name
if ($lettre) {
  $num = (Get-Partition -DriveLetter $lettre | Get-Disk).Number
  $pd = Get-PhysicalDisk | Where-Object { $_.DeviceId -eq "$num" }
  $vol = Get-Volume -DriveLetter $lettre
  Ajouter-Note ("  Disque {0}: {1} {2}, {3} Go libres sur {4}" -f $lettre, $pd.MediaType, $pd.BusType, [math]::Round($vol.SizeRemaining / 1GB), [math]::Round($vol.Size / 1GB))
}

Ajouter-Note '--- Réglages d''Ollama'
foreach ($n in 'OLLAMA_HOST', 'OLLAMA_FLASH_ATTENTION', 'OLLAMA_KV_CACHE_TYPE', 'OLLAMA_NUM_PARALLEL', 'OLLAMA_MAX_LOADED_MODELS', 'OLLAMA_CONTEXT_LENGTH', 'OLLAMA_KEEP_ALIVE', 'OLLAMA_MODELS') { Ajouter-Note "  $n = $(Lire-Reglage $n)" }
try { Ajouter-Note "  Version : $((Invoke-RestMethod http://127.0.0.1:11434/api/version -TimeoutSec 5).version)" } catch { Ajouter-Note '  Ollama ne répond pas sur ce PC.' }
try { (Invoke-RestMethod http://127.0.0.1:11434/api/ps -TimeoutSec 5).models | ForEach-Object { Ajouter-Note ("  Chargé : {0}, {1} Go dont {2} Go sur la carte" -f $_.name, [math]::Round($_.size / 1GB, 1), [math]::Round($_.size_vram / 1GB, 1)) } } catch {}
Get-Process ollama*, hermes*, python* | ForEach-Object { Ajouter-Note ("  Processus : {0} ({1} Mo) {2}" -f $_.ProcessName, [math]::Round($_.WorkingSet64 / 1MB), $_.Path) }

Ajouter-Note '--- Les 10 programmes qui prennent le plus de mémoire vive'
Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 10 | ForEach-Object { Ajouter-Note ("  {0,-30} {1,6} Mo" -f $_.ProcessName, [math]::Round($_.WorkingSet64 / 1MB)) }
Ajouter-Note '--- Lancés au démarrage de Windows'
Get-CimInstance Win32_StartupCommand | ForEach-Object { Ajouter-Note "  $($_.Name)" }

$lignes | Set-Content -Path $rapport -Encoding UTF8
Write-Host "`nDiagnostic enregistré sur le Bureau : $rapport" -ForegroundColor Cyan

Write-Host "`n=== Réglages proposés : rien ne change sans votre « o »" -ForegroundColor Yellow
Ajouter-Note '--- Réglages appliqués'
$change = $false
$voulu = [ordered]@{
  OLLAMA_FLASH_ATTENTION   = @('1', "calcul de l'attention plus rapide et plus économe en mémoire")
  OLLAMA_KV_CACHE_TYPE     = @('q8_0', 'la mémoire de conversation prend deux fois moins de place : plus du modèle tient sur la carte')
  OLLAMA_NUM_PARALLEL      = @('1', 'une conversation à la fois : pas de mémoire réservée en double')
  OLLAMA_MAX_LOADED_MODELS = @('1', 'un seul modèle chargé : il garde toute la carte et toute la mémoire vive')
}
foreach ($n in $voulu.Keys) {
  $val, $pourquoi = $voulu[$n]
  if ([Environment]::GetEnvironmentVariable($n, 'User') -eq $val) { Ajouter-Note "  $n vaut déjà $val"; continue }
  if (Demander-Accord "`n$n = $val ? ($pourquoi). Actuellement : $(Lire-Reglage $n)") {
    [Environment]::SetEnvironmentVariable($n, $val, 'User'); [Environment]::SetEnvironmentVariable($n, $val, 'Process'); $change = $true; Ajouter-Note "  Réglé : $n = $val"
  }
}
$haute = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
if ((powercfg /getactivescheme) -notmatch $haute) {
  if (Demander-Accord "`nMode d'alimentation « Performances élevées » ? (le processeur ne ralentit pas pendant que l'IA calcule ; le PC consomme un peu plus)") {
    powercfg /setactive $haute
    if ($LASTEXITCODE -eq 0) { Ajouter-Note '  Réglé : Performances élevées' } else { Ajouter-Note "  Ce mode n'existe pas sur ce PC : réglage laissé tel quel." }
  }
}
if ($change) {
  $app = Join-Path $env:LOCALAPPDATA 'Programs\Ollama\ollama app.exe'
  if ((Test-Path $app) -and (Demander-Accord "`nRedémarrer Ollama maintenant pour appliquer ? (attendez qu'aucune IA ne travaille : Job Hunter, Hermes)")) {
    Get-Process 'ollama app', ollama | Stop-Process -Force
    Start-Sleep 3
    Start-Process $app
    Ajouter-Note '  Ollama redémarré avec les nouveaux réglages.'
  } else {
    Ajouter-Note '  Les réglages prendront effet au prochain démarrage d''Ollama (icône près de l''horloge : Quit, puis relancez-le, ou redémarrez le PC).'
  }
}
$lignes | Set-Content -Path $rapport -Encoding UTF8
Write-Host "`nTerminé. Envoyez à Claude le fichier du Bureau : diagnostic-ia.txt" -ForegroundColor Cyan
Read-Host 'Entrée pour fermer'

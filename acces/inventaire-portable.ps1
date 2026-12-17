# Relevé du portable (HP Omen 15) pour l'audit des trois machines. LECTURE SEULE : ne modifie rien,
# n'installe rien, n'envoie rien sur Internet.
# Il écrit inventaire-portable.txt à côté de lui. Aucun numéro de série, adresse IP, adresse MAC ni nom d'utilisateur.
# Lancement : clic droit > Exécuter avec PowerShell, ou
#   powershell -ExecutionPolicy Bypass -File inventaire-portable.ps1
$ErrorActionPreference = "SilentlyContinue"
$ici = Split-Path -Parent $MyInvocation.MyCommand.Path
$sortie = Join-Path $ici "inventaire-portable.txt"
$L = New-Object System.Collections.Generic.List[string]
function Ajouter($texte) { $L.Add([string]$texte) }
function T([string]$titre) { Ajouter ""; Ajouter "== $titre" }

Ajouter ("Inventaire du portable, $(Get-Date -Format 'dd/MM/yyyy HH:mm')")
T "Système"
$os = Get-CimInstance Win32_OperatingSystem
Ajouter ("{0} build {1}" -f $os.Caption, $os.BuildNumber)
Ajouter ("Démarré depuis : " + $os.LastBootUpTime.ToString("dd/MM HH:mm"))
Ajouter ("RAM libre : {0:N1} Go sur {1:N1} Go" -f ($os.FreePhysicalMemory/1MB), ($os.TotalVisibleMemorySize/1MB))
$cs = Get-CimInstance Win32_ComputerSystem
Ajouter ("Modèle : $($cs.Manufacturer) $($cs.Model)")

T "Processeur"
Get-CimInstance Win32_Processor | ForEach-Object { Ajouter ("{0} ({1} cœurs, {2} threads)" -f $_.Name.Trim(), $_.NumberOfCores, $_.NumberOfLogicalProcessors) }

T "Mémoire"
Get-CimInstance Win32_PhysicalMemory | ForEach-Object { Ajouter ("{0} Go {1} MT/s {2} ({3})" -f ($_.Capacity/1GB), $_.ConfiguredClockSpeed, "$($_.PartNumber)".Trim(), $_.DeviceLocator) }
Ajouter ("Emplacements : " + (Get-CimInstance Win32_PhysicalMemoryArray | Measure-Object MemoryDevices -Sum).Sum)

T "Cartes graphiques"
Get-CimInstance Win32_VideoController | ForEach-Object { Ajouter ("{0} | pilote {1} du {2}" -f $_.Name, $_.DriverVersion, $(if ($_.DriverDate) { $_.DriverDate.ToString('dd/MM/yyyy') })) }
Get-ItemProperty "HKLM:\SYSTEM\ControlSet001\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0*" |
    Where-Object { $_.'HardwareInformation.qwMemorySize' } |
    ForEach-Object { Ajouter ("{0} : {1:N0} Go de mémoire vidéo" -f $_.DriverDesc, ($_.'HardwareInformation.qwMemorySize'/1GB)) }
if (Get-Command nvidia-smi) {
    Ajouter ("nvidia-smi : " + (nvidia-smi --query-gpu=name,driver_version,memory.total,temperature.gpu,power.limit --format=csv,noheader))
}

T "Disques"
Get-PhysicalDisk | ForEach-Object { Ajouter ("{0} | {1} | {2:N0} Go | {3}" -f $_.FriendlyName, $_.MediaType, ($_.Size/1GB), $_.BusType) }
Get-Volume | Where-Object { $_.DriveLetter -and $_.Size } | ForEach-Object { Ajouter ("{0}: {1:N0} Go libres sur {2:N0}" -f $_.DriveLetter, ($_.SizeRemaining/1GB), ($_.Size/1GB)) }

T "Réseau"
Get-NetAdapter -Physical | ForEach-Object { Ajouter ("{0} | {1} | {2} | {3}" -f $_.Name, $_.InterfaceDescription, $_.Status, $_.LinkSpeed) }

T "Batterie"
$b = Get-CimInstance Win32_Battery
if ($b) {
    Ajouter ("Charge : $($b.EstimatedChargeRemaining) %")
    $plein = (Get-CimInstance -Namespace root\wmi -ClassName BatteryFullChargedCapacity).FullChargedCapacity
    $neuf = (Get-CimInstance -Namespace root\wmi -ClassName BatteryStaticData).DesignedCapacity
    if ($plein -and $neuf) { Ajouter ("Capacité : {0:N0} % de la capacité d'origine" -f (100 * $plein / $neuf)) }
} else { Ajouter ("Pas de batterie détectée") }
Ajouter ("Mode d'alimentation : " + ((powercfg /getactivescheme) -replace ".*\(", "(" ))

T "Logiciels utiles au projet (présence seulement)"
$ollama = Get-Command ollama
Ajouter ("Ollama : " + $(if ($ollama) { (& ollama --version 2>&1 | Select-Object -Last 1) } else { "absent" }))
$apps = @(Get-StartApps | Select-Object -ExpandProperty Name)
foreach ($nom in "Claude", "RustDesk", "Discord", "Microsoft Edge", "Google Chrome", "Firefox") {
    Ajouter ("{0} : {1}" -f $nom, $(if ($apps | Where-Object { $_ -match [regex]::Escape($nom) }) { "installé" } else { "non trouvé" }))
}
Ajouter ("Client SSH : " + $(if (Get-Command ssh) { "présent" } else { "absent" }))
$sshd = Get-Service sshd
Ajouter ("Serveur SSH : " + $(if ($sshd) { $sshd.Status } else { "non installé" }))

T "Températures (si Windows les donne)"
$z = Get-CimInstance -Namespace root\wmi -ClassName MSAcpi_ThermalZoneTemperature
if ($z) { $z | ForEach-Object { Ajouter ("{0:N0} °C" -f ($_.CurrentTemperature / 10 - 273.15)) } } else { Ajouter ("Non disponibles sans outil dédié") }

[IO.File]::WriteAllLines($sortie, $L, (New-Object Text.UTF8Encoding $true))
$L | ForEach-Object { Write-Host $_ }
Write-Host ""
Write-Host "Relevé écrit dans : $sortie" -ForegroundColor Green
Write-Host "Relisez-le, puis donnez-le à Claude (copier-coller ou clé USB)." -ForegroundColor Green

# Installe Atomic Chat sur PC-NVIDIA et n'ouvre son serveur qu'à PC-AMD.
# À lancer sur PC-NVIDIA, dans une fenêtre PowerShell normale (Windows demandera l'accord administrateur pour le pare-feu seulement).
param([string]$PareFeu, [string]$PcAmd = "192.168.1.20")
$ErrorActionPreference = "Stop"
$Port = 1337
$Regle = "Atomic Chat pour Job Hunter (PC-AMD seulement)"

function Set-ReglePareFeu([string]$Exe, [string]$Adresse) {
    # Windows crée ses propres règles quand une application ouvre un port : trop larges, ou bloquantes. On ne touche qu'à celles d'Atomic Chat.
    foreach ($f in Get-NetFirewallApplicationFilter -PolicyStore PersistentStore) {
        if ([Environment]::ExpandEnvironmentVariables([string]$f.Program) -ieq $Exe) {
            $f | Get-NetFirewallRule | Where-Object { $_.Direction -eq "Inbound" -and $_.DisplayName -ne $Regle } | Disable-NetFirewallRule
        }
    }
    Get-NetFirewallRule -DisplayName $Regle -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    New-NetFirewallRule -DisplayName $Regle -Direction Inbound -Action Allow -Program $Exe -Protocol TCP -LocalPort $Port -RemoteAddress $Adresse | Out-Null
}

if ($PareFeu) {  # seconde passe, en administrateur
    try { Set-ReglePareFeu $PareFeu $PcAmd; exit 0 } catch { Write-Host $_ -ForegroundColor Red; Read-Host "Entrée pour fermer"; exit 1 }
}

# 1. Bonne machine, assez de place
if (-not (Get-CimInstance Win32_VideoController | Where-Object Name -match "NVIDIA")) { throw "Pas de carte NVIDIA ici : lancez ce script sur PC-NVIDIA." }
$libre = [math]::Round((Get-PSDrive $env:SystemDrive[0]).Free / 1GB)
Write-Host "Place libre sur $($env:SystemDrive) : $libre Go (il en faut environ 30)"
if ($libre -lt 30) { Write-Host "Pas assez de place ici : choisissez un autre disque dans Atomic Chat pour les modèles." -ForegroundColor Yellow }

# 2. Téléchargement vérifié, depuis la page officielle du projet
$nom = "Atomic.Chat_2.6.11_x64-setup.exe"
$empreinte = "123AE57DBEBCC62D761B8BB372D8006625C54C83E60140721A4F6A60359A0280"
$dossier = Join-Path $env:USERPROFILE "Downloads\atomic-chat-2.6.11"
$setup = Join-Path $dossier $nom
New-Item -ItemType Directory -Force $dossier | Out-Null
if (-not (Test-Path $setup) -or (Get-FileHash $setup -Algorithm SHA256).Hash -ne $empreinte) {
    Write-Host "Téléchargement d'Atomic Chat 2.6.11 (244 Mo)..."
    $ProgressPreference = "SilentlyContinue"
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest "https://github.com/AtomicBot-ai/Atomic-Chat/releases/download/v2.6.11/$nom" -OutFile $setup -UseBasicParsing
}
if ((Get-FileHash $setup -Algorithm SHA256).Hash -ne $empreinte) { Remove-Item $setup; throw "Le fichier reçu n'est pas celui publié par le projet. Il a été supprimé, rien n'est installé." }
Write-Host "Fichier vérifié." -ForegroundColor Green

# 3. Installation, avec les écrans habituels
Write-Host "Suivez l'installateur..."
Start-Process $setup -Wait

Write-Host @"

Dans Atomic Chat, dans cet ordre :
  1. Settings > Privacy (Confidentialité) : coupez « Analytics ».
  2. Hub : cherchez Qwen4-35B-A3B-Uncensored et téléchargez la version AD-IQ2_XS (24,2 Go).
  3. Server (Serveur) > Overview : choisissez ce modèle, puis « Start server ».
  4. Server (Serveur) > Remote access (Accès distant), carte « Local network » (Réseau local) :
     cliquez sur « Start local network ». Ne cliquez PAS sur « Start remote access » : c'est l'accès par Internet.
Si le pare-feu de Windows pose une question, cliquez sur Annuler : ce script règle l'accès lui-même.

J'attends le serveur. Laissez cette fenêtre ouverte, même pendant le téléchargement.
"@ -ForegroundColor Cyan

# 4. Dès que le serveur écoute sur le réseau, l'ouvrir à PC-AMD seulement
do {
    Start-Sleep 3
    $ecoute = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue | Where-Object LocalAddress -notin "127.0.0.1", "::1" | Select-Object -First 1
} until ($ecoute)
$exe = (Get-Process -Id $ecoute.OwningProcess).Path
Write-Host "Serveur trouvé : $exe"
$p = Start-Process powershell -Verb RunAs -Wait -PassThru -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -PareFeu `"$exe`" -PcAmd $PcAmd"
if ($p.ExitCode -ne 0) { throw "Le pare-feu n'a pas été réglé. Relancez ce script." }
if (Get-NetFirewallProfile | Where-Object { -not $_.Enabled }) { Write-Host "Attention : le pare-feu Windows est désactivé sur au moins un type de réseau, la règle n'y protège rien." -ForegroundColor Yellow }

# 5. Rendre la carte graphique à Atomic Chat. Le modèle reste installé dans Ollama.
if (Get-Command ollama -ErrorAction SilentlyContinue) { $ErrorActionPreference = "Continue"; ollama stop batiai/qwen4-35b:iq3 2>&1 | Out-Null }
Write-Host "`nC'est prêt : seul PC-AMD ($PcAmd) peut utiliser Atomic Chat par le réseau. Dites-le à Claude, qui testera." -ForegroundColor Green
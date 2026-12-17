# Ouvre PC-NVIDIA à PC-AMD : un shell (SSH) et, si Windows le permet, le Bureau à distance (une fenêtre).
# À lancer SUR PC-NVIDIA en double-cliquant sur lancer-en-admin.cmd (Windows demande l'autorisation administrateur).
# Accès limité au réseau de la maison. Le shell n'accepte que la clé de PC-AMD ci-dessous, jamais un mot de passe.
# Cette clé est la partie publique : elle ne permet pas d'entrer à elle seule.
$ErrorActionPreference = "Stop"
$Cle = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIK2up4w/h1ldv3gQ9eBcAJ06zDOjjsNO3pF2hS6AeA6h pc-amd-vers-pc-nvidia"
$Resume = New-Object System.Collections.Generic.List[string]
function Ajouter-Ligne([string]$Texte, [string]$Couleur = "Green") { $Resume.Add($Texte); Write-Host $Texte -ForegroundColor $Couleur }
function Demander-Accord([string]$Question) { (Read-Host "$Question (o/n)") -match '^[oOyY]' }
function Ajouter-Cle([string]$Fichier) {
    $dossier = Split-Path $Fichier
    if (-not (Test-Path $dossier)) { New-Item -ItemType Directory -Force $dossier | Out-Null }
    $actuel = if (Test-Path $Fichier) { [IO.File]::ReadAllText($Fichier) } else { "" }
    if ($actuel -notmatch [regex]::Escape($Cle.Split(" ")[1])) {
        if ($actuel -and -not $actuel.EndsWith("`n")) { $actuel += "`r`n" }
        [IO.File]::WriteAllText($Fichier, $actuel + $Cle + "`r`n", (New-Object Text.ASCIIEncoding))
    }
}

if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw "Il faut les droits administrateur : double-cliquez sur lancer-en-admin.cmd et acceptez la demande de Windows."
}

# Le compte ouvert à l'écran (celui qui recevra les connexions), même si l'autorisation a été donnée par un autre compte
$compte = (Get-CimInstance Win32_ComputerSystem).UserName
if (-not $compte) { $compte = "$env:USERDOMAIN\$env:USERNAME" }
$sid = (New-Object Security.Principal.NTAccount $compte).Translate([Security.Principal.SecurityIdentifier]).Value
$profil = (Get-CimInstance Win32_UserProfile | Where-Object { $_.SID -eq $sid }).LocalPath
$admin = try { [bool](Get-LocalGroupMember -SID "S-1-5-32-544" | Where-Object { $_.SID.Value -eq $sid }) } catch { $null }  # $null : inconnu
$nom = $compte.Split("\")[-1]
Write-Host "Compte : $compte ($(if ($admin) { 'administrateur' } elseif ($admin -eq $false) { 'standard' } else { 'droits inconnus' })), dossier $profil" -ForegroundColor Cyan

# --- 1. Le shell : serveur SSH de Windows --------------------------------------------------------
if (Demander-Accord "`nOuvrir un shell de ce PC à PC-AMD (SSH, avec la clé de PC-AMD seulement) ?") {
    if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) {
        $cap = Get-WindowsCapability -Online -Name "OpenSSH.Server*" | Select-Object -First 1
        Write-Host "Installation du serveur SSH de Windows (quelques minutes)..." -ForegroundColor Cyan
        Add-WindowsCapability -Online -Name $cap.Name | Out-Null
    }
    Set-Service sshd -StartupType Automatic
    Start-Service sshd   # crée la configuration et les clés du serveur au premier démarrage

    # PowerShell plutôt que l'invite de commandes à l'arrivée
    New-Item -Path "HKLM:\SOFTWARE\OpenSSH" -Force | Out-Null
    New-ItemProperty -Path "HKLM:\SOFTWARE\OpenSSH" -Name DefaultShell -Value "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -PropertyType String -Force | Out-Null

    # La clé de PC-AMD, avec des droits que seuls le compte, SYSTEM et les administrateurs ont
    $fichier = Join-Path $profil ".ssh\authorized_keys"
    Ajouter-Cle $fichier
    icacls $fichier /inheritance:r /grant "*${sid}:F" /grant "*S-1-5-18:F" /grant "*S-1-5-32-544:F" | Out-Null
    if ($admin -ne $false) {   # pour un administrateur, Windows lit ce fichier-là
        $fichier = "$env:ProgramData\ssh\administrators_authorized_keys"
        Ajouter-Cle $fichier
        icacls $fichier /inheritance:r /grant "*S-1-5-18:F" /grant "*S-1-5-32-544:F" | Out-Null
    }

    # Plus aucun mot de passe accepté : seulement la clé
    $conf = "$env:ProgramData\ssh\sshd_config"
    $copie = "$conf.avant-acces"
    if (-not (Test-Path $copie)) { Copy-Item $conf $copie }
    $texte = [IO.File]::ReadAllText($conf)
    if ($texte -match '(?m)^[ \t]*#?[ \t]*PasswordAuthentication[ \t]+\w+') {
        $texte = [regex]::Replace($texte, '(?m)^[ \t]*#?[ \t]*PasswordAuthentication[ \t]+\w+', 'PasswordAuthentication no', 1)
    } else { $texte = "PasswordAuthentication no`r`n" + $texte }
    [IO.File]::WriteAllText($conf, $texte, (New-Object Text.ASCIIEncoding))
    $ErrorActionPreference = "Continue"; $test = & "$env:SystemRoot\System32\OpenSSH\sshd.exe" -t 2>&1; $ok = $LASTEXITCODE -eq 0; $ErrorActionPreference = "Stop"
    if (-not $ok) { Copy-Item $copie $conf -Force; throw "La configuration SSH est refusée ($test) : remise comme avant. Prévenez Claude." }
    Restart-Service sshd

    # Pare-feu : seulement depuis le réseau de la maison
    $regle = Get-NetFirewallRule -Name "OpenSSH-Server-In-TCP" -ErrorAction SilentlyContinue
    if ($regle) { $regle | Set-NetFirewallRule -Enabled True -Profile Any; $regle | Get-NetFirewallAddressFilter | Set-NetFirewallAddressFilter -RemoteAddress LocalSubnet }
    else { New-NetFirewallRule -Name "OpenSSH-Server-In-TCP" -DisplayName "OpenSSH Server (sshd)" -Direction Inbound -Protocol TCP -LocalPort 22 -Action Allow -Profile Any -RemoteAddress LocalSubnet | Out-Null }

    $empreinte = (& "$env:SystemRoot\System32\OpenSSH\ssh-keygen.exe" -lf "$env:ProgramData\ssh\ssh_host_ed25519_key.pub") -split " " | Select-Object -Index 1
    Ajouter-Ligne "Shell : ouvert. Depuis PC-AMD : ssh pc-nvidia (compte $nom). Empreinte de ce PC : $empreinte"
} else { Ajouter-Ligne "Shell : laissé fermé" Yellow }

# --- 2. La fenêtre : Bureau à distance -----------------------------------------------------------
$edition = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion").EditionID
if ($edition -like "Core*") {
    Ajouter-Ligne "Fenêtre : Windows Famille ne peut pas recevoir le Bureau à distance. Il faudra un logiciel gratuit (à voir avec Claude)." Yellow
} elseif (Demander-Accord "`nOuvrir aussi le Bureau à distance (voir et piloter l'écran de ce PC depuis PC-AMD) ?") {
    Set-ItemProperty "HKLM:\System\CurrentControlSet\Control\Terminal Server" -Name fDenyTSConnections -Value 0
    Set-ItemProperty "HKLM:\System\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp" -Name UserAuthentication -Value 1
    $regles = @(Get-NetFirewallRule -Group "@FirewallAPI.dll,-28752" -ErrorAction SilentlyContinue)
    if (-not $regles) { $regles = @(Get-NetFirewallRule -DisplayGroup "Bureau à distance", "Remote Desktop" -ErrorAction SilentlyContinue) }
    if (-not $regles) { throw "Règles du pare-feu pour le Bureau à distance introuvables : prévenez Claude." }
    $regles | ForEach-Object { $_ | Set-NetFirewallRule -Enabled True; $_ | Get-NetFirewallAddressFilter | Set-NetFirewallAddressFilter -RemoteAddress LocalSubnet }
    if (-not $admin) { try { Add-LocalGroupMember -SID "S-1-5-32-555" -Member $sid } catch { } }
    Ajouter-Ligne "Fenêtre : Bureau à distance ouvert ($edition). Il demandera le mot de passe du compte $nom (pas le code PIN)."
} else { Ajouter-Ligne "Fenêtre : laissée fermée" Yellow }

$ip = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -like "192.168.*" -or $_.IPAddress -like "10.*" } | Select-Object -ExpandProperty IPAddress) -join ", "
Ajouter-Ligne "Adresse de ce PC : $ip ; Windows : $edition"
[IO.File]::WriteAllText((Join-Path ([Environment]::GetFolderPath("Desktop")) "acces-distance.txt"), ($Resume -join "`r`n"), (New-Object Text.UTF8Encoding $false))
Write-Host "`nC'est fait. Dis-le à Claude : il testera la connexion depuis PC-AMD." -ForegroundColor Cyan

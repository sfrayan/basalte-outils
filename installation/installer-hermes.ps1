# Met le modèle Qwen4 Uncensored (déjà téléchargé par Atomic Chat) dans Ollama, puis installe Hermes et le relie à ce modèle.
# À lancer sur PC-NVIDIA, dans une fenêtre PowerShell normale, pas en administrateur. Peut être relancé sans risque.
param([string]$Dossier, [string]$Modele = "qwen4-uncensored", [switch]$ModeleSeulement)
$ErrorActionPreference = "Stop"
$Contexte = 65536  # Hermes refuse de travailler à moins de 64 000
$Nom = "Qwen4-35B-A3B-Uncensored-AD-IQ2_XS"
$Tailles = @{ "$Nom-00001-of-00002.gguf" = 12709689632; "$Nom-00002-of-00002.gguf" = 11520258240 }

# Les programmes écrivent leur avancement sur la sortie d'erreur : seul leur code de retour compte.
function Invoke-Programme([string]$Exe, [string[]]$Arguments) {
    $ErrorActionPreference = "Continue"
    & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) { throw "Échec de : $Exe $($Arguments -join ' ')" }
}

# Lancé en administrateur, Hermes crée des fichiers que le compte normal ne peut plus ouvrir.
if (([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw "Fenêtre administrateur : ouvrez une fenêtre PowerShell normale, puis relancez ce script."
}

# 1. Ollama répond et sait importer un modèle en plusieurs morceaux
if (-not (Get-Command ollama -ErrorAction SilentlyContinue)) { throw "Ollama n'est pas installé ici : lancez ce script sur PC-NVIDIA." }
try { $api = Invoke-RestMethod "http://127.0.0.1:11434/api/version" -TimeoutSec 10 } catch { throw "Ollama ne répond pas : ouvrez l'application Ollama, puis relancez ce script." }
Write-Host "Ollama $($api.version)"
if ([version]($api.version -replace "[^0-9.].*$") -lt [version]"0.40.22") { throw "Ollama est trop ancien : mettez-le à jour (0.40.22 ou plus), puis relancez ce script." }

# 2. Import du modèle
$noms = (Invoke-RestMethod "http://127.0.0.1:11434/api/tags").models.name
if ($noms -contains "${Modele}:latest") {
    Write-Host "Le modèle $Modele est déjà dans Ollama." -ForegroundColor Green
} else {
    $racines = if ($Dossier) { @($Dossier) } else { @($env:APPDATA, $env:LOCALAPPDATA, "$HOME\Downloads") }
    Write-Host "Recherche du modèle téléchargé par Atomic Chat..."
    $complet = $racines | Where-Object { $_ -and (Test-Path $_) } |
        ForEach-Object { Get-ChildItem $_ -Recurse -Force -File -Filter "$Nom-00001-of-00002.gguf" -ErrorAction SilentlyContinue } |
        Where-Object {
            $d = $_.DirectoryName
            -not ($Tailles.Keys | Where-Object { $f = Join-Path $d $_; -not (Test-Path -LiteralPath $f) -or (Get-Item -LiteralPath $f).Length -ne $Tailles[$_] })
        } | Select-Object -First 1
    if (-not $complet) {
        throw "Modèle $Nom introuvable ou incomplet. Dans Atomic Chat, Settings > General montre le dossier des données : relancez ce script avec -Dossier `"ce dossier`"."
    }
    Write-Host "Trouvé : $($complet.DirectoryName)"

    $models = if ($env:OLLAMA_MODELS) { $env:OLLAMA_MODELS } else { "$HOME\.ollama\models" }
    $disque = (Split-Path $models -Qualifier).TrimEnd(":")
    $libre = [math]::Round((Get-PSDrive $disque).Free / 1GB)
    if ($libre -lt 30) { throw "Ollama copie le modèle : il faut environ 30 Go libres sur ${disque}:, il en reste $libre. Faites de la place, puis relancez." }

    $temp = Join-Path $env:TEMP "modelfile-$Modele"
    @"
FROM $(Join-Path $complet.DirectoryName "$Nom-*.gguf")
TEMPLATE {{ .Prompt }}
RENDERER qwen4
PARSER qwen4
PARAMETER num_ctx $Contexte
PARAMETER temperature 1
PARAMETER top_k 20
PARAMETER top_p 0.95
PARAMETER min_p 0
PARAMETER repeat_penalty 1
"@ | ForEach-Object { [IO.File]::WriteAllText($temp, $_, (New-Object Text.UTF8Encoding $false)) }
    Write-Host "Copie dans Ollama (24 Go, quelques minutes)..."
    Invoke-Programme "ollama" @("create", $Modele, "-f", $temp)
    Remove-Item $temp
}

# 3. La carte graphique doit être libre, puis le modèle doit répondre
while (Get-Process | Where-Object { $_.ProcessName -match "^atomic[ ._-]?chat" }) {
    Write-Host "Atomic Chat est ouvert et occupe la carte graphique. Quittez-le (aussi près de l'horloge)." -ForegroundColor Yellow
    Read-Host "Puis appuyez sur Entrée"
}
Write-Host "Premier essai du modèle (une minute environ)..."
$demande = @{ model = $Modele; stream = $false; think = $false; messages = @(@{ role = "user"; content = "Say hello in French, in one short sentence." }); options = @{ num_predict = 60 } } | ConvertTo-Json -Depth 5
$r = Invoke-RestMethod "http://127.0.0.1:11434/api/chat" -Method Post -Body $demande -ContentType "application/json" -TimeoutSec 600
if (-not $r.message.content) { throw "Le modèle est installé mais n'a rien répondu." }
Write-Host ("Il répond : {0} ({1} jetons par seconde)" -f $r.message.content.Trim(), [math]::Round($r.eval_count / ($r.eval_duration / 1e9))) -ForegroundColor Green
if ($ModeleSeulement) { return }

# 4. Hermes : Ollama lance l'installateur officiel du projet, puis règle l'adresse et le modèle
Write-Host "`nInstallation de Hermes. Répondez Yes à « Install now? »." -ForegroundColor Cyan
$ErrorActionPreference = "Continue"
ollama launch hermes --model $Modele --config  # sans redirection : il pose des questions
if ($LASTEXITCODE -ne 0) { throw "L'installation de Hermes n'a pas abouti. Vous pouvez relancer ce script." }
$ErrorActionPreference = "Stop"

$env:Path = [Environment]::GetEnvironmentVariable("Path", "User") + ";" + [Environment]::GetEnvironmentVariable("Path", "Machine")
$hermes = (Get-Command hermes -ErrorAction SilentlyContinue).Source
if (-not $hermes) { $hermes = "$env:LOCALAPPDATA\hermes\hermes-agent\venv\Scripts\hermes.exe" }
if (-not (Test-Path $hermes)) { throw "Hermes est installé mais sa commande est introuvable. Fermez cette fenêtre, ouvrez-en une autre et relancez ce script." }

# 5. Sécurités : un humain accepte chaque commande à risque, jamais une IA
Invoke-Programme $hermes @("config", "set", "approvals.mode", "manual")
Invoke-Programme $hermes @("config", "set", "model.context_length", "$Contexte")
$config = Get-Content "$env:LOCALAPPDATA\hermes\config.yaml" -Raw
if ($config -notmatch "(?m)^approvals:\s*\r?\n(?:[ \t]+.*\r?\n)*?[ \t]+mode:\s*['`"]?manual") { throw "Le réglage de sécurité n'a pas été enregistré : n'utilisez pas encore Hermes, prévenez Claude." }

$travail = Join-Path $HOME "Hermes"
New-Item -ItemType Directory -Force $travail | Out-Null
Write-Host @"

C'est prêt. Pour parler à Hermes, ouvrez une NOUVELLE fenêtre PowerShell :
    cd "$travail"
    hermes

Il demandera votre accord avant une commande qu'il juge dangereuse : lisez-la avant d'accepter.
N'utilisez jamais --yolo ni /yolo : cela supprime ces demandes.
"@ -ForegroundColor Green

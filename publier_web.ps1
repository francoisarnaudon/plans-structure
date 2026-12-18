# Publication des plans sur GitHub Pages.
# Premiere fois : cree le depot, pousse, allume Pages.
# Les fois suivantes : envoie seulement les plans modifies. MEME ADRESSE.
param(
  [string]$Compte = "",          # vide = le compte GitHub CONNECTE sur ce poste
  [string]$Depot  = "plans-structure",   # depot COMMUN a tous les projets
  [string]$Nom    = "",
  [string]$Email  = "",
  [switch]$Public,
  [switch]$Prive
)

# SURTOUT PAS "Stop" ici. Le .bat lance `powershell` = Windows PowerShell 5.1,
# ou le moindre message d'un exe sur la sortie d'erreur (gh qui dit "vous
# n'etes pas connecte") devient une erreur TERMINANTE : le script mourait
# instantanement et la fenetre se refermait sans rien afficher.
# Tout le controle passe de toute facon par $LASTEXITCODE et des Echec
# explicites, verifies un par un.
$ErrorActionPreference = "Continue"
$PSNativeCommandUseErrorActionPreference = $false

# Filet de securite : plus jamais de fermeture muette.
trap {
  Write-Host ""
  Write-Host "Erreur inattendue :" -ForegroundColor Red
  Write-Host $_ -ForegroundColor Red
  Write-Host ""
  Read-Host "Entree pour fermer"
  exit 1
}
# On se recale TOUJOURS sur le dossier du script : c'est la protection contre
# le piege classique (un terminal ouvert ailleurs, et git init part sur C:).
Set-Location -LiteralPath $PSScriptRoot
Write-Host ""
Write-Host "Dossier publie : $PSScriptRoot" -ForegroundColor Cyan

function Echec($m) { Write-Host ""; Write-Host $m -ForegroundColor Red; Read-Host "Entree pour fermer"; exit 1 }
function Etape($m) { Write-Host ""; Write-Host "-> $m" -ForegroundColor Yellow }

# --- 1. git ---------------------------------------------------------------
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
  $env:Path = [Environment]::GetEnvironmentVariable("Path","Machine") + ";" +
              [Environment]::GetEnvironmentVariable("Path","User")
}
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
  Etape "Installation de Git (une seule fois)..."
  if (Get-Command winget -ErrorAction SilentlyContinue) {
    winget install --id Git.Git --source winget --silent --accept-source-agreements --accept-package-agreements
    $env:Path = [Environment]::GetEnvironmentVariable("Path","Machine") + ";" +
                [Environment]::GetEnvironmentVariable("Path","User")
  }
  if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Host ""
    Write-Host "Git n'est pas encore utilisable." -ForegroundColor Red
    Write-Host "1) S'il vient d'etre installe : FERMEZ cette fenetre et relancez publier.bat."
    Write-Host "2) Sinon installez-le depuis https://git-scm.com puis relancez publier.bat."
    Echec "Arret ici."
  }
}

# --- 2. GitHub CLI --------------------------------------------------------
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
  # L'explorateur Windows transmet l'environnement de l'ouverture de session :
  # gh peut etre installe et pourtant invisible ici. On relit le PATH reel
  # AVANT de conclure qu'il manque, sinon on relance winget a chaque fois.
  $env:Path = [Environment]::GetEnvironmentVariable("Path","Machine") + ";" +
              [Environment]::GetEnvironmentVariable("Path","User")
}
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
  Etape "Installation de l'outil GitHub (une seule fois)..."
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Echec "winget est introuvable. Installez GitHub CLI depuis https://cli.github.com puis relancez."
  }
  # --source winget explicitement : la source Microsoft Store peut etre
  # inaccessible (certificat refuse) et ferait echouer une installation
  # pourtant possible
  winget install --id GitHub.cli --source winget --silent --accept-source-agreements --accept-package-agreements
  $env:Path = [Environment]::GetEnvironmentVariable("Path","Machine") + ";" +
              [Environment]::GetEnvironmentVariable("Path","User")
  if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    Write-Host ""
    Write-Host "L'outil GitHub n'est pas encore utilisable." -ForegroundColor Red
    Write-Host "1) Le plus souvent il est installe mais pas encore visible :"
    Write-Host "   FERMEZ cette fenetre, rouvrez-la, relancez publier.bat."
    Write-Host "2) Si le probleme persiste, installez-le a la main depuis"
    Write-Host "   https://cli.github.com  puis relancez publier.bat."
    Echec "Arret ici."
  }
}

# --- 3. connexion GitHub --------------------------------------------------
gh auth status *> $null
if ($LASTEXITCODE -ne 0) {
  Etape "Connexion a GitHub (votre navigateur va s'ouvrir)..."
  gh auth login --hostname github.com --git-protocol https --web
  if ($LASTEXITCODE -ne 0) { Echec "Connexion a GitHub abandonnee." }
}

# Chacun publie sur SON compte : celui qui est connecte sur ce poste.
if (-not $Compte) {
  $Compte = (gh api user --jq .login 2>$null | Select-Object -First 1)
  if ($Compte) { $Compte = "$Compte".Trim() }
  if (-not $Compte) { Echec "Impossible de lire le compte GitHub connecte (gh api user)." }
}
Write-Host "Compte GitHub : $Compte" -ForegroundColor Cyan

# --- 4. identite git ------------------------------------------------------
if (-not (Test-Path ".git")) {
  Etape "Preparation du dossier..."
  git init -b main *> $null
  if ($LASTEXITCODE -ne 0) { git init *> $null; git checkout -b main *> $null }
}
if (-not (git config user.name))  {
  if (-not $Nom)   { $Nom   = Read-Host "Votre nom (pour l'historique des versions)" }
  git config user.name $Nom
}
if (-not (git config user.email)) {
  if (-not $Email) { $Email = Read-Host "Votre e-mail" }
  git config user.email $Email
}

# GitHub Pages ignore les dossiers commencant par _ sans ce fichier temoin
if (-not (Test-Path ".nojekyll")) { New-Item -ItemType File ".nojekyll" | Out-Null }

# --- 5. taille ------------------------------------------------------------
$Mo = [math]::Round(((Get-ChildItem -Recurse -File -Force |
        Where-Object { $_.FullName.Split([IO.Path]::DirectorySeparatorChar) -notcontains '.git' } |
        Measure-Object -Property Length -Sum).Sum / 1MB), 1)
Write-Host "Poids des plans : $Mo Mo"
if ($Mo -gt 900) {
  Write-Host "ATTENTION : au-dela de 1 Go, GitHub refuse le depot." -ForegroundColor Red
  Write-Host "Republiez moins de feuilles, ou cochez 'Repartir de zero' dans l'outil." -ForegroundColor Red
}

# --- 6. enregistrement ----------------------------------------------------
# UNE SEULE version gardee, jamais d'historique : le site n'en a pas besoin,
# et l'historique faisait enfler le depot a chaque publication (1,2 Go pour
# le seul projet de reference en deux mois ; a plusieurs projets on depassait vite la
# limite de GitHub). Bonus : une ancienne version en clair ne survit pas.
Etape "Enregistrement des plans..."
git add -A
git diff --cached --quiet
if ($LASTEXITCODE -eq 0) {
  Write-Host "   (aucun changement depuis la derniere publication)"
} else {
  $msg = "plans du " + (Get-Date -Format "dd/MM/yyyy HH:mm")
  git rev-parse --verify HEAD *> $null
  if ($LASTEXITCODE -eq 0) {
    git checkout --orphan _neuf *> $null
    git commit -m $msg *> $null
    git branch -D main *> $null
    git branch -m main *> $null
    git reflog expire --expire=now --all *> $null
    git gc --prune=now --quiet *> $null
  } else {
    git commit -m $msg *> $null
  }
}

# --- 7. chiffrement : verifie A CHAQUE publication, projet par projet ------
# Un projet = un sous-dossier avec donnees.js ; son garde.js porte un sel
# quand ses plans sont chiffres. Un SEUL projet en clair suffit a exiger la
# confirmation : il partirait lisible par tous a cote des autres.
$enClair = @()
$projets = @(Get-ChildItem -Directory | Where-Object { Test-Path (Join-Path $_.FullName "donnees.js") })
foreach ($d in $projets) {
  $g = Join-Path $d.FullName "garde.js"
  if (-not ((Test-Path $g) -and ((Get-Content $g -Raw) -match '"sel"'))) { $enClair += $d.Name }
}
if (-not $Prive) {
  Write-Host ""
  if ($enClair.Count -eq 0) {
    Write-Host "PUBLICATION PUBLIQUE - PLANS CHIFFRES ($($projets.Count) projet(s))" -ForegroundColor Green
    Write-Host "Le depot est public, mais les plans sont chiffres : seul le"
    Write-Host "mot de passe de chaque projet permet de les lire. Transmettez-le"
    Write-Host "par un AUTRE canal que le lien."
  } else {
    Write-Host "PUBLICATION PUBLIQUE - PLANS EN CLAIR : $($enClair -join ', ')" -ForegroundColor Yellow
    Write-Host "Ces plans seront lisibles par tous : le depot apparait sur" -ForegroundColor Yellow
    Write-Host "votre profil GitHub, la page peut etre trouvee par Google," -ForegroundColor Yellow
    Write-Host "et toute copie faite par un tiers sera definitive." -ForegroundColor Yellow
    Write-Host ""
    Write-Host "Pour les proteger : relancez Visionneuse web dans Revit en"
    Write-Host "cochant  Proteger les plans par un mot de passe."
    Write-Host ""
    $ok = Read-Host "Tapez PUBLIER pour continuer, autre chose pour annuler"
    if ($ok -ne "PUBLIER") { Echec "Publication annulee. Rien n'a ete mis en ligne." }
  }
  Write-Host ""
}

# --- 8. depot distant -----------------------------------------------------
git remote get-url origin *> $null
$origine = $(if ($LASTEXITCODE -eq 0) { (git remote get-url origin 2>&1 | Select-Object -First 1) } else { "" })
# Garde-fou : un dossier copie depuis le poste d'un collegue reste relie A SON
# depot. L'envoi force (--force) remplacerait alors SES plans par les votres.
if ($origine -and -not ("$origine" -like "*github.com/$Compte/*" -or "$origine" -like "*github.com:$Compte/*")) {
  Write-Host ""
  Write-Host "Ce dossier est relie au depot d'un AUTRE compte :" -ForegroundColor Red
  Write-Host "   $origine"
  Write-Host "Vous etes connecte en : $Compte"
  Write-Host "Rien n'a ete envoye. Utilisez votre propre dossier de plans partages"
  Write-Host "(sans le sous-dossier cache .git copie depuis un autre poste)."
  Echec "Arret ici."
}
if (-not $origine) {
  # PUBLIC par defaut. Attention : ce n'est pas qu'une question de prix.
  # Une page GitHub Pages est publique MEME depuis un depot prive (le
  # controle d'acces est reserve a GitHub Enterprise Cloud) ; sur un compte
  # gratuit, -Prive empeche simplement la page d'exister.
  $vis = $(if ($Prive) { "--private" } else { "--public" })
  Etape "Creation du depot $Compte/$Depot ($($vis.Trim('-')))..."
  gh repo create "$Compte/$Depot" $vis --source . --remote origin --push
  if ($LASTEXITCODE -ne 0) { Echec "Le depot n'a pas pu etre cree (nom deja pris ?)." }
} else {
  Etape "Envoi vers $origine ..."
  # --force : chaque publication REMPLACE la precedente (pas d'historique)
  git push -u origin main --force
  if ($LASTEXITCODE -ne 0) { Echec "L'envoi a echoue - lisez le message ci-dessus." }
}

# --- 9. GitHub Pages ------------------------------------------------------
Etape "Activation de la page web..."
gh api "repos/$Compte/$Depot/pages" *> $null
if ($LASTEXITCODE -ne 0) {
  gh api -X POST "repos/$Compte/$Depot/pages" -f "source[branch]=main" -f "source[path]=/" *> $null
  if ($LASTEXITCODE -ne 0) {
    Write-Host ""
    Write-Host "Pages n'a pas pu etre active automatiquement." -ForegroundColor Red
    Write-Host "Cause la plus frequente : le depot est PRIVE et le compte n'est pas GitHub Pro."
    Write-Host "Allez sur https://github.com/$Compte/$Depot/settings/pages"
    Write-Host "et choisissez la branche main, dossier / (root)."
  }
}

$url = "https://$Compte.github.io/$Depot/"
Write-Host ""
Write-Host "==========================================================" -ForegroundColor Green
Write-Host " Publie. Le lien a envoyer (tous les projets, il ne changera plus) :" -ForegroundColor Green
Write-Host "   $url" -ForegroundColor White
Write-Host "==========================================================" -ForegroundColor Green
Write-Host " La toute premiere publication peut demander 1 a 2 minutes."
Set-Clipboard -Value $url -ErrorAction SilentlyContinue
Write-Host " (le lien est copie dans le presse-papier)"
Read-Host "Entree pour fermer"

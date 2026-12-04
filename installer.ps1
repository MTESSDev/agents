# Installe (ou retire) les agents du dépôt pour Claude Code et GitHub Copilot.
#
# Un agent = un dossier contenant :
#   instructions.md   le prompt (corps commun aux deux outils)
#   agent.json        description + champs d'en-tête propres à chaque outil ("claude", "copilot")
# Le nom de l'agent est le nom du dossier. Les champs de "claude" et "copilot" sont recopiés
# tels quels dans l'en-tête YAML : un nouveau champ ne demande aucune modification de ce script.
#
# Usage :
#   .\installer.ps1 -Cible "C:\chemin\projet"                     # tous les agents, dans le projet
#   .\installer.ps1 -Cible utilisateur                            # tous les agents, pour tous les projets
#   .\installer.ps1 -Cible utilisateur -Agents a,b                # seulement ces agents
#   .\installer.ps1 -Cible utilisateur -Agents a -Retirer         # supprime les fichiers générés
param(
    [Parameter(Mandatory)][string]$Cible,
    [string[]]$Agents,
    [switch]$Retirer
)
$ErrorActionPreference = 'Stop'

# --- Dossiers de destination ---
if ($Cible -eq 'utilisateur') {
    $dossierClaude = Join-Path $env:USERPROFILE '.claude\agents'
    $dossierCopilot = Join-Path $env:USERPROFILE '.copilot\agents'
} else {
    if (-not (Test-Path $Cible -PathType Container)) { throw "Dossier de projet introuvable : $Cible" }
    $dossierClaude = Join-Path $Cible '.claude\agents'
    $dossierCopilot = Join-Path $Cible '.github\agents'
}

# --- Agents disponibles : tout dossier qui contient instructions.md ---
$disponibles = @(Get-ChildItem $PSScriptRoot -Directory |
    Where-Object { Test-Path (Join-Path $_.FullName 'instructions.md') } |
    ForEach-Object { $_.Name } | Sort-Object)

if ($Agents) {
    # Au retrait, l'agent peut ne plus exister dans le dépôt (renommé ou supprimé).
    $inconnus = @($Agents | Where-Object { -not $Retirer -and $disponibles -notcontains $_ })
    if ($inconnus) {
        throw "Agent(s) inconnu(s) : $($inconnus -join ', '). Disponibles : $($disponibles -join ', ')"
    }
    $selection = @($Agents | Sort-Object -Unique)
    $invalides = @($selection | Where-Object { $_ -notmatch '^[a-z0-9]+(-[a-z0-9]+)*$' })
    if ($invalides) { throw "Nom d'agent invalide (minuscules, chiffres, tirets) : $($invalides -join ', ')" }
} else {
    if ($Retirer) { throw "-Retirer exige -Agents : nommez les agents à retirer." }
    $selection = $disponibles
}

function Get-CheminsGeneres([string]$nom) {
    @{
        Claude  = Join-Path $dossierClaude "$nom.md"
        Copilot = Join-Path $dossierCopilot "$nom.agent.md"
        # Commande /agent-<nom> (skill invocable à la main) : en tapant /agent, on voit tous les agents installés.
        Commande = Join-Path (Split-Path $dossierClaude -Parent) "skills\agent-$nom\SKILL.md"
    }
}

# --- Retrait ---
if ($Retirer) {
    foreach ($nom in $selection) {
        $chemins = Get-CheminsGeneres $nom
        foreach ($chemin in $chemins.Values) {
            if (Test-Path $chemin) { Remove-Item $chemin -Confirm:$false; Write-Host "Retiré : $chemin" }
        }
        # Dossier de la commande, seulement s'il est vide (il pourrait contenir autre chose).
        $dossierCommande = Split-Path $chemins.Commande -Parent
        if ((Test-Path $dossierCommande) -and -not (Get-ChildItem $dossierCommande -Force)) { Remove-Item $dossierCommande -Confirm:$false }
    }
    return
}

# --- Génération YAML (chaînes entre apostrophes : les descriptions contiennent « : ») ---
function ConvertTo-ValeurYaml($valeur, [switch]$Guillemets) {
    if ($valeur -is [array]) { return '[' + ((@($valeur) | ForEach-Object { ConvertTo-ValeurYaml $_ -Guillemets }) -join ', ') + ']' }
    if ($valeur -is [bool]) { return $valeur.ToString().ToLower() }
    if ($valeur -is [int] -or $valeur -is [long] -or $valeur -is [double] -or $valeur -is [decimal]) { return [string]$valeur }
    $texte = [string]$valeur
    # Sans guillemets seulement si c'est sans ambiguïté (pas de « : », « # », ni mot réservé YAML).
    if (-not $Guillemets -and $texte -match '^[A-Za-z][A-Za-z0-9 ,._/-]*$' -and $texte -notmatch '^(true|false|yes|no|on|off|null)$') { return $texte }
    return "'" + $texte.Replace("'", "''") + "'"
}

# Où trouver la source : l'URL du dépôt si elle est connue (utile à l'équipe), sinon le chemin local.
$source = $null
try { $source = (& git -C $PSScriptRoot remote get-url origin 2>$null) } catch { }
if (-not $source) { $source = $PSScriptRoot }

function New-Entete([string]$dossierAgent, [string]$description, $champs) {
    # Un champ "name" dans la section de l'outil remplace le nom du dossier (ex. nom affiché dans Copilot).
    $nom = $dossierAgent
    if ($champs -and $champs.name) { $nom = $champs.name }
    # Commentaires YAML : visibles pour qui ouvre le fichier, ignorés par l'outil (jamais envoyés au modèle).
    $lignes = @('---',
        "# Fichier généré : ne le modifiez pas ici, vos changements seraient écrasés.",
        "# Source : $source ($dossierAgent/instructions.md et agent.json),",
        "# puis relancez installer.ps1 depuis ce dépôt.",
        "name: $(ConvertTo-ValeurYaml $nom)", "description: $(ConvertTo-ValeurYaml $description)")
    if ($champs) {
        foreach ($p in $champs.PSObject.Properties) {
            if ($p.Name -ne 'name') { $lignes += "$($p.Name): $(ConvertTo-ValeurYaml $p.Value)" }
        }
    }
    $lignes += '---'
    return ($lignes -join "`n") + "`n`n"
}

# --- Lecture et validation de tous les agents avant d'écrire quoi que ce soit ---
$aEcrire = @()
foreach ($nom in $selection) {
    if ($nom -notmatch '^[a-z0-9]+(-[a-z0-9]+)*$') { throw "Nom de dossier invalide (minuscules, chiffres, tirets) : $nom" }
    $dossier = Join-Path $PSScriptRoot $nom
    $fichierJson = Join-Path $dossier 'agent.json'
    if (-not (Test-Path $fichierJson)) { throw "$nom : agent.json manquant" }
    try { $config = Get-Content $fichierJson -Raw -Encoding utf8 | ConvertFrom-Json }
    catch { throw "$nom : agent.json invalide ($($_.Exception.Message))" }
    if (-not $config.description) { throw "$nom : champ « description » manquant dans agent.json" }

    $corps = (Get-Content (Join-Path $dossier 'instructions.md') -Raw -Encoding utf8).TrimEnd()
    $chemins = Get-CheminsGeneres $nom
    $aEcrire += @{ Chemin = $chemins.Claude;  Contenu = (New-Entete $nom $config.description $config.claude) + $corps + "`n" }
    $aEcrire += @{ Chemin = $chemins.Copilot; Contenu = (New-Entete $nom $config.description $config.copilot) + $corps + "`n" }

    # Commande /agent-<nom> (Claude Code) : délègue la demande à l'agent. Le nom vient du dossier du skill.
    $enteteCommande = @('---',
        "# Fichier généré : ne le modifiez pas ici, vos changements seraient écrasés.",
        "# Source : $source ($nom/agent.json), puis relancez installer.ps1 depuis ce dépôt.",
        "description: $(ConvertTo-ValeurYaml $config.description)",
        "argument-hint: '[ce que l''agent doit faire]'",
        'disable-model-invocation: true',
        '---') -join "`n"
    $corpsCommande = "Délègue cette demande à l'agent ``$nom`` avec l'outil Agent (subagent_type : ``$nom``), en la lui transmettant telle quelle : `$ARGUMENTS`n`nSi aucune demande n'est donnée, demande à l'utilisateur ce que l'agent doit traiter.`n`nL'agent ne voit pas les images collées dans cette conversation : si la demande en vise une, demande d'abord son chemin sur disque à l'utilisateur et transmets ce chemin à l'agent.`n`nSi l'agent termine par des questions, pose-les à l'utilisateur, puis transmets les réponses au même agent (SendMessage) plutôt que d'en lancer un nouveau."
    $aEcrire += @{ Chemin = $chemins.Commande; Contenu = $enteteCommande + "`n`n" + $corpsCommande + "`n" }
}

# --- Écriture (UTF-8 sans BOM) ---
$utf8SansBom = New-Object System.Text.UTF8Encoding($false)
foreach ($f in $aEcrire) {
    New-Item -ItemType Directory -Force (Split-Path $f.Chemin -Parent) | Out-Null
    [IO.File]::WriteAllText($f.Chemin, $f.Contenu, $utf8SansBom)
}

Write-Host "Installé ($($selection.Count)) : $($selection -join ', ')"
Write-Host "Claude  : $dossierClaude"
Write-Host "Copilot : $dossierCopilot"

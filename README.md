# Agents

Agents partagés entre les projets, pour Claude Code et GitHub Copilot.

Chaque agent est un dossier qui contient une source unique. L'installeur à la racine génère les deux formats :

- Claude Code : `.claude/agents/<nom>.md`
- GitHub Copilot : `.github/agents/<nom>.agent.md`
- Claude Code, en plus : une commande `/agent-<nom>` (`.claude/skills/agent-<nom>/SKILL.md`). En tapant `/agent` dans Claude Code, vous voyez tous les agents installés. La commande délègue votre demande à l'agent : `/agent-capitaine-accessibilite vérifie le composant bouton`. Claude ne délègue pas toujours de lui-même, cette commande garantit l'appel.

Ne modifiez pas les fichiers générés : modifiez la source, puis relancez l'installeur. Chaque fichier généré le rappelle dans son en-tête, avec l'adresse du dépôt source. Ce rappel est un commentaire YAML : l'outil l'ignore et il n'est jamais envoyé au modèle.

## Installation

```powershell
# Tous les agents, dans un projet (.claude/agents et .github/agents, à committer)
.\installer.ps1 -Cible "C:\chemin\projet"

# Tous les agents, pour tous les projets (~/.claude/agents et ~/.copilot/agents)
.\installer.ps1 -Cible utilisateur

# Seulement certains agents
.\installer.ps1 -Cible "C:\chemin\projet" -Agents capitaine-accessibilite,autre-agent

# Retirer des agents installés
.\installer.ps1 -Cible utilisateur -Agents autre-agent -Retirer
```

Relancer l'installeur écrase les fichiers générés avec la version courante de la source. Après avoir renommé ou supprimé un agent, retirez l'ancien nom avec `-Retirer` (il n'a pas besoin d'exister encore dans le dépôt), sinon l'ancien fichier reste en place.

**Projet ou utilisateur ?** L'installation utilisateur rend un agent disponible partout. Les descriptions de tous les agents installés sont toutefois chargées dans chaque session. Installez donc en mode utilisateur les agents d'usage général, et en mode projet (avec `-Agents`) ceux qui ne servent qu'à certains projets ou que l'équipe doit avoir.

## Dialoguer avec un agent, lui montrer des images

Un agent appelé par `/agent-<nom>` (ou délégué par Claude) travaille comme sous-agent. Il ne voit ni la conversation ni les images qui y sont collées. Il ne peut pas non plus poser de questions en cours de route : il les rend à la fin, et Claude vous les relaie. Pour un agent avec qui l'on dialogue, comme `caporal-maquette` :

- **Claude Code (sous-agent)** : donnez le chemin des captures (`/agent-caporal-maquette analyse _plans/captures/accueil.png`).
- **Claude Code (session dédiée)** : dans un terminal, `claude --agent caporal-maquette` ouvre une session où l'agent est votre interlocuteur direct. Vous pouvez y coller des images et itérer.
- **GitHub Copilot** : choisissez l'agent dans le sélecteur du chat. Il devient votre interlocuteur, et vous pouvez y coller des images.

## Ajouter un agent

Créez un dossier `<nom>/` (minuscules, chiffres, tirets) qui contient :

| Fichier | Contenu |
|---|---|
| `instructions.md` | Le prompt, commun aux deux outils. |
| `agent.json` | `description` (quand invoquer l'agent), puis les champs d'en-tête propres à chaque outil sous `claude` et `copilot`. |

```json
{
  "description": "Quand utiliser cet agent.",
  "claude": { "tools": "Read, Grep, Glob", "model": "sonnet", "effort": "medium" },
  "copilot": { "tools": ["read", "search"], "reasoning-effort": "medium" }
}
```

L'installeur recopie tels quels les champs de `claude` et `copilot` dans l'en-tête YAML. Un nouveau champ ne demande donc aucune modification du script. Quelques notes :

- Nom : par défaut, le nom du dossier. Claude Code n'accepte que ce format (minuscules et tirets). Copilot affiche son champ `name` : ajoutez `"name": "Nom affiché"` sous `copilot` pour un nom avec espaces et accents.
- Claude Code : `tools` est une chaîne séparée par des virgules. Sans `tools`, l'agent hérite de tous les outils de la session, y compris les serveurs MCP. `skills` (liste) précharge des skills dans l'agent ; un skill absent est ignoré sans erreur.
- Copilot : pas de champ pour les skills ; il les découvre lui-même dans `.github/skills`, `.claude/skills` ou `~/.copilot/skills`.
- Copilot : `tools` est une liste (alias documentés : `read`, `search`, `edit`, `execute`, `web`). Ne mettez `model` que sous la forme de l'ID inséré par l'autocomplétion de VS Code, par exemple `["<ID préféré>", "<ID de repli>"]`.

## Agents

| Agent | Rôle |
|---|---|
| [caporal-maquette](caporal-maquette/) (« Caporal maquette » dans Copilot) | Analyse une interface à partir de captures d'écran (réponse dans la conversation, avec questions et orientations), ou conçoit une interface à partir d'un besoin. Livre une maquette HTML UTD dans `_plans/maquettes/<nom>/`, ou un artéfact sur demande (Claude Code seulement). Utilise toujours le dernier build d'UTD (`dist/`, documentation comprise) d'une branche du dépôt privé `utd-webcomponents-prive`. Nommez la branche dans la demande (« avec la branche 5.1.0 ») : l'agent la copie dans `_plans/maquettes/_utd/` et la réutilise ensuite. Il faut un accès Git à ce dépôt. |
| [capitaine-accessibilite](capitaine-accessibilite/) (« Capitaine accessibilité » dans Copilot) | Audite en lecture seule le code et le rendu selon SGQRI 008 3.0, puis écrit dans `_plans/audits-accessibilite/<cible>-<date>.md` un rapport de tâches, chacune avec le modèle et l'effort de réflexion suggérés. |

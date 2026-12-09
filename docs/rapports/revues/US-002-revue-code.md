# US-002 — Revue de code

| Champ | Valeur |
|---|---|
| US | [US-002 — Pipeline de PR et vérification requise `ci-ok`](../../../backlog/US-002-pipeline-pr-ci-ok.md) |
| Branche | Revue a posteriori sur `main` (HEAD `7ad8b29`). Livraison d'origine : PR #1 (`33ad7c0`, `d5a13b8`) |
| Date | 2026-12-09 |
| Périmètre | `.github/workflows/ci.yml` (jobs `changements`, `outillage`, `go`, `web`, `ci-ok`, déclencheurs, droits, concurrence), `tools/ci/changements.sh`, `tools/ci/outils.yml`, `tools/ci/verifier-eslint.sh`, `tools/ci/verifier-modules.sh`, `.golangci.yml`, `.github/dependabot.yml`, hook `tools/git-hooks/pre-commit`, `.gitleaks.toml`, `tools/github/configurer-depot.sh` (ensemble de règles `protection-main`), section « Contribuer » du README |
| Références | [D10](../../decisions/D10-forge-ci-cd.md) (MP1 à MP5), [D12](../../decisions/D12-indicateurs-qualite.md), [cicd.md](../../processus/cicd.md) |
| Hors revue (connu) | Portes de sécurité (jobs `secrets`, `sast`, `config`, govulncheck et Trivy) : [US-003](US-003-revue-code.md). Job `publication` et règles d'`env/demo` : US-007. Jobs `e2e` et parité des traductions : ajoutés par les US du front |
| Verdict | **Conforme après corrections** (0 bloquante, 2 majeures, 1 mineure, 3 suggestions) |

## Vérifications exécutées

Aucun appel AWS. Appels GitHub en lecture seule.

| Commande | Résultat |
|---|---|
| `actionlint` (image épinglée de `tools/ci/outils.yml`) | 0 constat |
| `zizmor --offline --persona=pedantic .` (image épinglée) | `No findings to report` sur `ci.yml` et `dependabot.yml` (la CI tourne en `regular`) |
| `shellcheck --severity=style` sur `tools/ci/*.sh` ; `--severity=warning` sur tous les scripts de `tools/` | 0 constat |
| Recherche des `uses:` de `ci.yml` non épinglés par empreinte de 40 caractères | Aucun (AC8) |
| `changements.sh` sur `a140c5e..7ad8b29` (backlog et docs seuls) | `modules_go=[]`, tous les drapeaux à `false` : jobs ignorés (AC3) |
| `changements.sh` sur `ef453cb..81edd3f` (`infra/canal`, `services/interactions`, `services/place-de-marche`) | `["services/interactions","services/place-de-marche"]`, `web=false` : seuls les modules touchés (AC1) |
| `gh api …/rulesets/<protection-main>` | `bypass_actors: []`, règles `deletion`, `non_fast_forward`, `pull_request`, `required_status_checks` = `ci-ok` lié à l'application GitHub Actions (`integration_id` 15368) (AC7, configuration) |
| `gh api …/actions/permissions/workflow` | `default_workflow_permissions: read` (AC8) |
| `gh api …/actions/runs?event=schedule` | Exécutions quotidiennes présentes, vertes les 2026-12-07 et 2026-12-08 |

## Points forts

- **Vérification requise unique et fermée par défaut** : `ci-ok` dépend de tous les jobs, tourne en `if: always()` et n'accepte que `success` ou `skipped` (`ci.yml:426-443`) ; un job annulé ou un `changements` en échec la rend rouge. La vérification est liée à l'application GitHub Actions dans l'ensemble de règles (`configurer-depot.sh:102`) : un statut posté par un autre acteur ne peut pas la satisfaire.
- **Moindre privilège systématique** : `permissions: {}` au niveau du workflow (`ci.yml:15`), droits ouverts job par job et commentés quand ils dépassent la lecture ; `persist-credentials: false` sur chaque `checkout` ; toutes les actions épinglées par empreinte avec la version en commentaire, mises à jour par Dependabot avec un délai de 7 jours (`dependabot.yml:9-10`).
- **Filtre de chemins maison** (`changements.sh`), sans action tierce (MP3) : noms de modules validés par expression régulière avant d'entrer dans le JSON de la matrice (`:23`, `:39-42`), ce qui écarte toute injection dans `fromJSON` ; tout s'exécute hors `pull_request` (`:55-60`, `:99-101`), donc `main` et la planification quotidienne couvrent l'ensemble.
- **Concurrence juste** : annulation des exécutions précédentes en PR seulement (`ci.yml:17-19`, AC5) ; `main` n'annule jamais une exécution en cours.
- **Outils épinglés par empreinte dans un seul fichier** (`tools/ci/outils.yml`), identiques en CI et sur le poste, dépôt monté en lecture seule (`:9`).
- **Hook pre-commit robuste** : gitleaks local, sinon repli Docker sur l'image épinglée lue dans `outils.yml` ; échec explicite si aucun des deux n'est disponible, sans contournement (`pre-commit:11-28`, AC6).
- **Couverture publiée sans bloquer** : résumé de l'exécution et artefact par module (`ci.yml:244-255`), conforme à AC1 et au report du seuil au sprint 2 (D12).
- **`verifier-modules.sh`** n'ignore que les lignes `missing ziphash` des modules locaux reliés par `replace`, toute autre erreur de `go mod verify` échoue (`:42-53`).

## Issues

### Bloquantes

Aucune.

### Majeures

1. `backlog/US-002-pipeline-pr-ci-ok.md`, section « Réalisation et preuves restantes » — **preuves GitHub d'AC1 à AC5, AC7 et AC9 non archivées.**
   Constat : la fiche liste huit preuves « à faire sur GitHub, après la poussée » (PR de démonstration Go, PR docs seule, PR à test rouge, double poussée, refus de poussée directe et forcée, durée < 15 min). Aucun rapport de tests n'existe pour US-002 (ligne « Rapport de test » vide, aucun fichier dans `docs/rapports/tests/`), et aucune de ces preuves n'est archivée ailleurs dans le dépôt. La Definition of Done est pourtant cochée « sur les preuves du Suivi ». La configuration est juste (vérifiée ci-dessus), mais le comportement exigé par AC4 (fusion refusée), AC5 (annulation), AC7 (poussées refusées) et AC9 (durée) n'est pas démontré par une trace.
   Correction : produire `docs/rapports/tests/US-002-rapport-tests.md` avec, par AC, le lien de l'exécution ou de la PR (les PR de documentation fusionnées depuis valent pour AC3, une PR de service pour AC1 et AC9), la sortie des deux poussées refusées sur `main` (AC7) et le relevé `configurer-depot.sh --relever`. Les démonstrations manquantes (test rouge, double poussée) se rejouent sur une branche jetable. Puis renseigner le Suivi. Dev : testeur.

2. `tools/ci/changements.sh` — **filtre de chemins sans test automatisé, alors qu'une erreur y est silencieuse.**
   Constat : un fichier mal classé produit des jobs `skipped`, que `ci-ok` accepte (`ci.yml:440`) : une régression du filtre rend la CI verte sans rien vérifier, en PR. Le filtre contient des règles non triviales (outillage global, `libs/` et `contracts/` globaux, dépendances croisées vers `place-de-marche` en `:93-97`) et a déjà évolué depuis US-002 (`infra/<module>`, `infra/observabilite`, `infra/k8s`). Les cas prouvés à la livraison l'ont été une fois, à la main, sur un dépôt d'essai. Le dépôt dispose pourtant de `tools/tests/`, exécuté par le job `outillage` (`ci.yml:79-85`), qui ne couvre pas ce script.
   Correction : ajouter `tools/tests/changements.sh`, qui crée un dépôt git jetable et vérifie les sorties pour au moins : docs seule (rien), un service (ce service seul), `libs/` (tous), `contracts/` (Go et web), `.github/` (tout), `services/controle` (avec `place-de-marche`), nom de module invalide (échec), évènement `push` (tout). Dev : devops.

### Mineures

1. `tools/ci/changements.sh:93-97` — **règle croisée en dur et absente de l'en-tête.** La liste `services/transactions services/interactions services/controle infra/identite infra/canal` déclenche `services/place-de-marche` (tests d'intégration de ce module). L'en-tête (`:14-15`) décrit les règles de déclenchement sans la mentionner, et la liste devra être tenue à jour à la main à chaque nouveau composant. Correction : la nommer (`DEPENDANCES_PLACE_DE_MARCHE=(…)`) et l'ajouter à la liste des règles de l'en-tête ; idéalement, la couvrir par un cas du test de la majeure 2. Dev : devops.

### Suggestions

- **s1** — `tools/github/configurer-depot.sh:100` : `strict_required_status_checks_policy: false` n'exige pas qu'une PR soit à jour avec `main`. Avec une CI filtrée par chemins, deux PR vertes séparément peuvent donner un `main` rouge après fusion ; la planification quotidienne et l'exécution sur `push` le détectent après coup. À consigner comme choix assumé dans `cicd.md`, ou à passer à `true` si le rythme des fusions le permet. Dev : devops.
- **s2** — `backlog/US-002-pipeline-pr-ci-ok.md`, AC2 : l'AC cite `tsc --noEmit`, la CI lance `npm run typecheck` (`tsc -b`, `ci.yml:329-330`) depuis la correction M1 de la [revue d'US-010](US-010-revue-code.md), qui est plus stricte. Mettre le texte de l'AC ou la fiche à jour pour éviter une lecture contradictoire. Dev : devops.
- **s3** — `tools/git-hooks/pre-commit:24` : `exit $?` après le tube est sans effet sous `set -e` et `pipefail` (le script s'est déjà arrêté en cas d'échec). `exit 0` ou la suppression de la ligne lève l'ambiguïté. Dev : devops.

## Points contrôlés sans remarque

- AC1 : `go vet`, golangci-lint (`.golangci.yml` commun, `gosec` activé), `go test -race -cover` et construction de l'image sans poussée (`ci.yml:262-273`, ignorée sur `push`) pour les seuls modules retenus.
- AC2 : `tsc -b`, contrôle des règles ESLint obligatoires (`verifier-eslint.sh` sur la configuration résolue : `react/no-danger` et `jsx-a11y` en erreur), ESLint `--max-warnings=0`, Vitest avec couverture.
- AC3 : `secrets` s'exécute aussi sur une PR de documentation (sans `needs`), ce qui est voulu ; les autres jobs sont `skipped`, `ci-ok` vert.
- AC6 : instructions d'installation du hook dans le README (`README.md:26-31`).
- PR de forks : SARIF non publiés (`SARIF_PUBLIABLE`, `ci.yml:27`) et approbation requise pour les contributeurs externes.

Observation hors périmètre, pour US-007 : au relevé du 2026-12-09, seul l'ensemble de règles `protection-main` existe sur le dépôt ; `protection-env-demo` et `ecriture-env-demo`, créés par `configurer-depot.sh` (`:129-154`), sont absents. À vérifier dans la revue d'US-007.

## Synthèse

| Gravité | Nombre | Dev |
|---|---|---|
| Bloquante | 0 | — |
| Majeure | 2 | testeur (1), devops (2) |
| Mineure | 1 | devops |
| Suggestion | 3 | devops |

Prêt à fusionner : **avec corrections** (majeures 1 et 2). Le pipeline est sain et durci ; les écarts portent sur la preuve des AC et sur l'absence de filet automatique sous le filtre de chemins.

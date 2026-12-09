# Rapport de tests — US-002 Pipeline de PR et vérification requise `ci-ok`

| Champ | Valeur |
|---|---|
| US | [US-002](../../../backlog/US-002-pipeline-pr-ci-ok.md) |
| Date | 2026-12-09 |
| Fonction | Test |
| Dépôt | https://github.com/QVL-Collector/collector (public) |
| Périmètre | Workflow [ci.yml](../../../.github/workflows/ci.yml), filtre [changements.sh](../../../tools/ci/changements.sh), ensemble de règles `protection-main`, réglages Actions du dépôt : AC1 à AC9 |
| Méthode | Lecture seule : API GitHub (`gh api`) sur les rulesets, les réglages Actions et les exécutions de CI des PR récentes ; relecture du workflow ; test automatisé du filtre. Aucune poussée sur `main`, aucun réglage modifié |
| Verdict | **Conforme avec réserves** : AC1 à AC5, AC8 et AC9 prouvés par des exécutions réelles ; AC7 prouvé par la configuration seulement ; AC6 non rejoué ; quatre constats ci-dessous |

## Preuves par AC

| AC | Preuve | Résultat | Statut |
|---|---|---|---|
| AC1 | Run [48354024937](https://github.com/QVL-Collector/collector/actions/runs/48354024937) (`fix/images-cve-2026-12-09`, modifie `services/interactions`) : jobs et étapes relevés par `actions/runs/{id}/jobs`, artefacts par `actions/runs/{id}/artifacts` | Jobs Go exécutés : `services/interactions` et `services/place-de-marche` seulement ; Front et « Workflows et scripts » ignorés. Étapes du job : `go vet`, golangci-lint, « Tests unitaires (race, couverture) », « Publier la couverture (non bloquante au sprint 1) », « Construire l'image sans la pousser ». Artefacts `couverture-services-interactions` et `couverture-services-place-de-marche` | Conforme, voir constat 1 |
| AC2 | Run [47831496296](https://github.com/QVL-Collector/collector/actions/runs/47831496296), job « Front (web) » | Étapes réussies : « Types (tsc -b) », « Règles ESLint obligatoires (jsx-a11y, react/no-danger) », « ESLint », « Parité des traductions FR/EN », « Tests unitaires (Vitest, couverture) » | Conforme |
| AC3 | Run [48364671560](https://github.com/QVL-Collector/collector/actions/runs/48364671560) (`docs/revues-us-001-003`, PR #78, `docs/` seul) | Semgrep, Go, Front, Playwright, « Workflows et scripts », Trivy : `skipped`. `ci-ok` : `success`. PR #78 fusionnée. Durée totale 31 s | Conforme, voir constat 2 |
| AC4 | Run [47840983712](https://github.com/QVL-Collector/collector/actions/runs/47840983712) (`feat/US-020-photo-securisee`, PR #59) | Étape « Tests unitaires (race, couverture) » de `Go (services/place-de-marche)` en échec, `ci-ok` : `failure`. La PR #59 n'est fusionnée qu'à 15:19:41, après le run vert [47848220353](https://github.com/QVL-Collector/collector/actions/runs/47848220353) (fin 15:11:13). Cinq runs de PR en échec sur cette même étape relevés sur les 100 derniers runs en échec | Conforme |
| AC5 | Runs de la PR #81 : [48367943046](https://github.com/QVL-Collector/collector/actions/runs/48367943046) démarré à 17:57:25, annulé à 17:58:02 au démarrage de [48368062327](https://github.com/QVL-Collector/collector/actions/runs/48368062327) (17:58:01) ; ce dernier annulé à son tour par une troisième poussée ; [48366245552](https://github.com/QVL-Collector/collector/actions/runs/48366245552) : job `Go (services/place-de-marche)` `cancelled` | Exécution précédente annulée à chaque nouvelle poussée (`concurrency`, `cancel-in-progress` en `pull_request`) | Conforme, voir constat 3 |
| AC6 | Hook [pre-commit](../../../tools/git-hooks/pre-commit) | Non rejoué dans ce rapport. Seule preuve disponible : l'essai sur le poste consigné le 2026-10-26 dans le Suivi de l'US | Non rejoué |
| AC7 | `gh api repos/QVL-Collector/collector/rulesets/25888824` | `protection-main`, `enforcement: active`, cible `~DEFAULT_BRANCH`, `bypass_actors: []`, règles `deletion`, `non_fast_forward`, `pull_request`, `required_status_checks` = `ci-ok` seule (`integration_id` 15368, GitHub Actions) | Conforme par la configuration ; poussées directe et forcée non tentées (lecture seule), voir constat 4 |
| AC8 | `grep 'uses:' .github/workflows/*.yml` ; `gh api …/actions/permissions`, `…/actions/permissions/workflow`, `…/actions/permissions/selected-actions` | 31 `uses:` dans `ci.yml`, toutes épinglées par empreinte de 40 caractères ; `permissions: {}` en tête du workflow. Dépôt : `default_workflow_permissions: read`, `can_approve_pull_request_reviews: false`, `allowed_actions: selected`, `sha_pinning_required: true`, actions GitHub plus `golangci/golangci-lint-action@*` seulement | Conforme |
| AC9 | Durées des runs (`run_started_at` → `updated_at`) | Run [48354024937](https://github.com/QVL-Collector/collector/actions/runs/48354024937) (un service, `services/interactions`, plus `place-de-marche` en aval) : 12 min 51 s. Run [47831496296](https://github.com/QVL-Collector/collector/actions/runs/47831496296) (tous les modules) : 10 min 52 s. Le job le plus long est `Go (services/place-de-marche)` (10 à 12 min) | Conforme (< 15 min), marge faible |

## Test automatisé du filtre

Le filtre [changements.sh](../../../tools/ci/changements.sh) décide quels jobs tournent : une erreur rend `ci-ok` vert sans rien vérifier. `tools/tests/changements.sh` (PR [#89](https://github.com/QVL-Collector/collector/pull/89)) le rejoue dans un dépôt Git jetable (28 cas, job « Workflows et scripts ») : documentation seule, documentation d'un service, front, service isolé, service ou module d'infra amont de `place-de-marche`, `libs/`, `contracts/`, outillage de CI, scripts, manifestes, diff depuis la base commune, `push`, `schedule`, `workflow_dispatch`, `GITHUB_OUTPUT` et résumé, PR sans `BASE` ou `TETE`, base inconnue, front absent, nom de module invalide.

Le cas « base inconnue » a révélé une anomalie sur `main` au 2026-12-09 : `git diff` en échec dans une substitution de processus n'arrêtait pas le script ; la liste des fichiers restait vide et tous les jobs étaient ignorés, `ci-ok` vert. Corrigée dans la PR #89 : le diff est calculé avant la lecture et son échec arrête le filtre. Risque réel faible en CI (`fetch-depth: 0`), mais rien ne l'empêchait.

## Constats

1. **AC1, « ce seul service »** : une PR sur `services/interactions` lance aussi `services/place-de-marche`. C'est voulu par le filtre (tests de bout en bout de `place-de-marche` sur `transactions`, `interactions`, `controle`, `identite`, `canal`), mais l'AC n'est pas tenu à la lettre pour ces cinq modules. Aucune PR récente ne touche un service seul sans aval ; le cas est couvert par le test du filtre (« service isolé »).
2. **AC3** : sur une PR `docs/` seule, gitleaks (`Secrets`) et « Compteurs de sécurité (I6) » tournent quand même. Ils ne dépendent pas du filtre ; durée 31 s, sans effet sur la fusion.
3. **AC5, effet de bord sur `main`** : `cancel-in-progress` est faux hors PR, mais GitHub ne garde qu'une exécution en attente par groupe de concurrence. Les exécutions en attente sur `main` sont annulées sans job quand une autre arrive : 4 des 12 derniers runs de `push` sur `main` sont `cancelled` (dont `3258d19`, `e61eeff`), ces commits n'ont pas de CI propre ; seul le commit suivant est vérifié.
4. **AC7, réglages de la règle** : la règle `pull_request` exige 0 approbation (projet solo) et `strict_required_status_checks_policy` est faux : une PR verte sur une base ancienne reste fusionnable sans rejouer la CI sur la base à jour. La file de fusion n'est pas activée.

## Verdict

Conforme avec réserves. Reste à faire : rejouer AC6 (commit d'un secret fictif refusé par le hook) et AC7 en écriture (poussée directe et forcée refusées) sur une branche jetable, si l'on veut une preuve d'exécution et pas seulement de configuration.

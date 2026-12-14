# Collector

Collector.shop est une marketplace d'objets de collection entre particuliers.
Ce dépôt contient le POC (proof of concept) de Collector.shop, réalisé dans le cadre du bloc CESI « Superviser et assurer le développement des applications logicielles ».

Les règles de travail du projet (rôles, circuits, statuts, Definition of Done, conventions git) sont dans [docs/PILOTAGE.md](docs/PILOTAGE.md).

## État actuel

- **Phase** : POC terminé le 2026-12-14. Les trois sprints sont clos ; les **33 US du [backlog](backlog/BACKLOG.md) sont livrées** et validées par Martin ([sprint-1.md](backlog/sprints/sprint-1.md), [sprint-2.md](backlog/sprints/sprint-2.md), [sprint-3.md](backlog/sprints/sprint-3.md), bilan de clôture). Prochaine étape : soutenance ([presentation/](presentation/)).
- **AWS** : 4 sessions (2026-11-20, 2026-12-09, 2026-12-11, 2026-12-14), coût cumulé ≈ 3,10 $ sur 50 $ ([couts.csv](docs/mesures/couts.csv), [sessions.csv](docs/mesures/sessions.csv)) ; environnement éteint, inventaire vide depuis le 2026-12-14.
- **Décisions** : D01 à D14 tranchées ; D03, D05, D06 et D08 confirmées par XP01 à XP03 le 2026-11-20 (EKS, RabbitMQ, Keycloak, ALB). Suivi dans [docs/decisions/INDEX.md](docs/decisions/INDEX.md).
- **Code** : quatre services Go dans [services/](services/) (Place de marché, Contrôle, Interactions, Transactions), front React dans [web/](web/), IaC, canal, identités, observabilité et chart applicatif dans [infra/](infra/README.md), scripts d'allumage, d'extinction, de contrôle et de démonstration dans [tools/](tools/README.md).
- **Dette ouverte** : registre et décisions dans [analyse-dette.md](docs/mesures/analyse-dette.md) § 5.

## Démarrer / arrêter

Rien ne tourne en continu : l'environnement AWS est allumé pour un usage précis, puis éteint ([D11](docs/decisions/D11-iac-allumage-cout.md)).

```bash
bash tools/bootstrap.sh            # une fois (couche persistante), rejouable sans effet
bash tools/up.sh --fin-lab 17:05   # heure de fin lue sur le compteur du lab
bash tools/down.sh                 # à terminer avant « End Lab »
```

`bash tools/status.sh` affiche l'état et le coût estimé ; `bash tools/alb.sh ouvrir|fermer` ouvre l'ALB à Internet après un contrôle vert. IaC dans [infra/](infra/README.md), scripts dans [tools/](tools/README.md). Tir de démonstration : `bash tools/demo.sh --contexte <contexte>` ; déroulé de la démonstration : [demo-script.md](presentation/demo-script.md).

## Contribuer : hook pre-commit et CI

**Hook pre-commit gitleaks** (obligatoire, une fois par clone) : il refuse tout commit dont les changements indexés contiennent un secret.

```bash
git config core.hooksPath tools/git-hooks
```

Il utilise `gitleaks` s'il est installé, sinon l'image épinglée de [tools/ci/outils.yml](tools/ci/outils.yml) (Docker requis). Un faux positif se traite dans [.gitleaks.toml](.gitleaks.toml), jamais par `--no-verify`.

**CI** ([.github/workflows/ci.yml](.github/workflows/ci.yml)) : sur chaque PR vers `main` et chaque poussée sur `main`. Processus et portes : [cicd.md](docs/processus/cicd.md). `ci-ok` est la seule vérification requise ; une PR qui ne touche que la documentation la rend verte sans autre job.

| Chemin modifié | Jobs exécutés |
|---|---|
| `services/<service>/**`, `infra/<module>/**` (si `go.mod`) | Go pour ce module |
| `libs/**`, `contracts/**`, `.github/**`, `tools/ci/**`, `.golangci.yml` | Go pour tous les modules (et front pour `contracts/` et l'outillage) |
| `web/**` | Front |
| `.github/**`, `tools/**`, `*.sh` | Workflows et scripts : actionlint, zizmor, shellcheck |

Ce que la CI attend d'un nouveau module :

- **Service Go** : `services/<service>/go.mod` (nom en minuscules), construit avec `GOWORK=off` ; `Dockerfile` dans le même dossier, construit depuis la racine du dépôt (`docker build -f services/<service>/Dockerfile .`). Job : `go mod verify`, `go vet`, golangci-lint ([.golangci.yml](.golangci.yml)), `go test -race -cover` (couverture publiée, non bloquante au sprint 1), construction de l'image sans poussée.
- **Module Go d'infrastructure** : `infra/<module>/go.mod` (par exemple [infra/identite/](infra/identite/README.md), tests du realm Keycloak par testcontainers), même job que les services, sans image.
- **Front** : `web/package.json` et `web/package-lock.json` ; dépendances de développement `typescript`, `eslint` avec `eslint-plugin-react` et `eslint-plugin-jsx-a11y`, `vitest` et `@vitest/coverage-v8`. `react/no-danger` et les règles `jsx-a11y` doivent être actives en erreur, sinon le job échoue.

**Portes de sécurité** (bloquantes, seuils de [devsecops.md](docs/processus/devsecops.md) § 3) : gitleaks (diff de la PR, historique complet sur `main`), govulncheck (vulnérabilité Go atteignable), Semgrep (règles du projet dans [tools/ci/semgrep/](tools/ci/semgrep/), sévérité ERROR), Trivy `fs` (verrou npm), `config` (infra, Dockerfile, manifests, charts) et `image` (critique ou élevée corrigeable, secret embarqué). La CI tourne aussi chaque jour sur `main`. Les journaux n'affichent que des compteurs ; le détail est publié en SARIF dans l'onglet sécurité, les compteurs I6 dans l'artefact `i6`.

**Exceptions** : uniquement dans [.trivyignore](.trivyignore), une entrée précédée de ses champs (composant, justification, mesure compensatoire, validation, date de création) et d'une échéance `exp:` à 30 jours au plus ; `tools/ci/verifier-exceptions.sh` refuse une entrée incomplète ou échue. Une exception d'image porte le champ `images` (dépôts visés) et ne s'applique qu'à ces images ; une entrée sans ce champ ne vaut que pour les analyses `config` et `fs` ([exceptions-cible.sh](tools/ci/exceptions-cible.sh), SEC-J6-01). Aucune exception Semgrep en ligne (`nosemgrep` est ignoré).

Mêmes outils sur le poste : `docker compose -f tools/ci/outils.yml run --rm actionlint` (ou `zizmor --offline .github`, `shellcheck <script>`) ; portes de sécurité : `bash tools/ci/semgrep.sh`, `bash tools/ci/trivy.sh config . config`, `bash tools/ci/verifier-exceptions.sh` (Docker et `jq` requis). Réglages du dépôt GitHub (protection de `main`, détection de secrets) : [tools/github/configurer-depot.sh](tools/github/configurer-depot.sh).

## Carte des documents

État vérifié le 2026-12-14 sur le contenu du dépôt.

### Pilotage et cadrage

| Emplacement | Contenu | État |
|---|---|---|
| [README.md](README.md) | Entrée du dépôt : objectif, état, démarrer/arrêter, carte des documents | Disponible |
| [docs/PILOTAGE.md](docs/PILOTAGE.md) | Règles du projet : rôles, circuits, statuts, Definition of Done, conventions git | Disponible |
| [docs/00-cadrage/contexte-et-grille.md](docs/00-cadrage/contexte-et-grille.md) | Contexte de l'entreprise, travail demandé, grille d'évaluation | Disponible |
| [docs/00-cadrage/exigences.md](docs/00-cadrage/exigences.md) | Exigences fonctionnelles et non fonctionnelles reformulées | Disponible |
| [docs/00-cadrage/environnement-learner-lab.md](docs/00-cadrage/environnement-learner-lab.md) | Contraintes de l'environnement AWS Academy Learner Lab (recherche documentaire du 2026-10-09, à confirmer par la sonde du premier jour) | Disponible |
| [docs/decisions/D01-fonctionnalite-poc.md](docs/decisions/D01-fonctionnalite-poc.md) | D01 : exigences reformulées et fonctionnalité métier du POC | Disponible |
| [docs/decisions/D02-decoupage-applicatif.md](docs/decisions/D02-decoupage-applicatif.md) | D02 : architecture cible V1, découpage applicatif, périmètre du POC | Disponible |
| [docs/decisions/D03-hebergement-orchestration.md](docs/decisions/D03-hebergement-orchestration.md) | D03 : hébergement et orchestration AWS (Confirmée (XP01) : EKS, repli ECS Fargate) | Disponible |
| [docs/decisions/D04-stack.md](docs/decisions/D04-stack.md) | D04 : stack back et front (Go ; React, TypeScript et MUI) | Disponible |
| [docs/decisions/](docs/decisions/) | Décisions D05 à D14 (`Dxx-*.md`) | Disponible |
| [docs/decisions/INDEX.md](docs/decisions/INDEX.md) | Index et statut des décisions | Disponible |
| [docs/decisions/_GABARIT.md](docs/decisions/_GABARIT.md) | Gabarit d'une décision | Disponible |

### Architecture, processus, sécurité

| Emplacement | Contenu | État |
|---|---|---|
| [docs/architecture/architecture-technique.md](docs/architecture/architecture-technique.md) | Architecture logique de la V1 (option B, quatre services) et tranche du POC, v1.1 | Disponible |
| [docs/architecture/schemas/](docs/architecture/schemas/) | Schémas Mermaid : vue logique, vue AWS, livraison, flux de mise en vente, sécurité | Disponible |
| [docs/processus/](docs/processus/) | `developpement.md`, `qualite-indicateurs.md`, `devsecops.md`, `cicd.md`, `tests.md`, `competences-formation.md`, `session-aws-3.md` (déroulé d'une session AWS) | Disponible |
| [docs/securite/exigences-securite.md](docs/securite/exigences-securite.md) | Analyse de menaces (validée, révisée pour l'option B) et exigences de sécurité V1 | Disponible |
| [docs/securite/plan-remediation-si.md](docs/securite/plan-remediation-si.md) | Plan de remédiation priorisé du parc du SI (existant et application) | Disponible |
| Exploitation | Pas de `docs/exploitation.md` : démarrer/arrêter et chaque script dans [tools/README.md](tools/README.md) ; couches IaC, cluster, NodePorts et règles de l'ALB dans [infra/README.md](infra/README.md) ; déroulé d'une session AWS dans [session-aws-3.md](docs/processus/session-aws-3.md) ; démonstration dans [demo-script.md](presentation/demo-script.md) | Disponible (réparti) |

### Expérimentations, mesures, audits

| Emplacement | Contenu | État |
|---|---|---|
| [docs/experimentations/](docs/experimentations/) | Protocoles et résultats des expérimentations XP00 à XP03 | Disponible |
| [docs/experimentations/_GABARIT.md](docs/experimentations/_GABARIT.md) | Gabarit d'une expérimentation | Disponible |
| [sandbox/](sandbox/) | Scripts des expérimentations (`XPnn-*/`), jetables | Disponible |
| [docs/mesures/](docs/mesures/) | `indicateurs-sprint-N.md`, `analyse-dette.md`, `sessions.csv`, `couts.csv`, preuves par US (`US-xxx/`) | Disponible |
| [docs/mesures/charge/](docs/mesures/charge/) | Résultats des tirs de charge (k3d le 2026-12-07, AWS le 2026-12-09 et le 2026-12-11) | Disponible |
| [docs/audits/](docs/audits/) | Audits J6 regroupés pour les trois sprints : `audit-architecture-2026-12-09.md`, `audit-securite-2026-12-09.md` | Disponible |
| [docs/rapports/](docs/rapports/) | Rapports de test (`tests/`) et revues de code (`revues/`) par US | Disponible |

### Backlog

| Emplacement | Contenu | État |
|---|---|---|
| [backlog/BACKLOG.md](backlog/BACKLOG.md) | Backlog ordonné, estimation, chemin critique, ordre de coupe | Disponible |
| [backlog/](backlog/) | 33 user stories (`US-xxx-*.md`), toutes livrées | Disponible |
| [backlog/_GABARIT-US.md](backlog/_GABARIT-US.md) | Gabarit d'une user story | Disponible |
| [backlog/sprints/](backlog/sprints/) | Contenu, revue, rétrospective et clôture de chaque sprint (`sprint-N.md`) | Disponible |

### Code et infrastructure

| Emplacement | Contenu | État |
|---|---|---|
| [services/](services/) | Un dossier par service déployable : `place-de-marche`, `controle`, `interactions`, `transactions` | Disponible |
| [web/](web/) | Front React : catalogue, espace vendeur, écran admin, espace acheteur ; tests Playwright local (`e2e/`) et site déployé (`e2e-deploye/`) | Disponible |
| [tests/acceptance/](tests/acceptance/) | Vide : les tests d'acceptation (nommés par US et AC, par exemple `US-020-AC4`) sont à côté du code de chaque service et dans `web/e2e/US-xxx/` ; rapports dans [docs/rapports/tests/](docs/rapports/tests/) | Sans objet |
| [tests/charge/](tests/charge/) | Scénarios k6 (consultation, vague de soumissions) et Job du tir dans le cluster | Disponible |
| [infra/](infra/README.md) | IaC Terraform (couches persistante et éphémère), chart applicatif, Flux, canal, identités, observabilité, socle Kubernetes (D03, D08, D11) | Disponible |
| [tools/](tools/README.md) | `bootstrap.sh`, `up.sh`, `down.sh`, `status.sh`, `alb.sh`, contrôles après déploiement, de cloisonnement et d'observabilité, `demo.sh`, preuves de session | Disponible |
| [.github/workflows/ci.yml](.github/workflows/ci.yml) | Pipeline de PR et de `main`, vérification requise `ci-ok` (D10) | Disponible |
| [tools/ci/](tools/ci/), [tools/git-hooks/](tools/git-hooks/), [tools/github/](tools/github/) | Filtre de chemins et outils de CI, hook pre-commit, réglages du dépôt GitHub | Disponible |

### Soutenance

| Emplacement | Contenu | État |
|---|---|---|
| [presentation/](presentation/) | [plan-soutenance.md](presentation/plan-soutenance.md), [demo-script.md](presentation/demo-script.md), [faq-architecture.md](presentation/faq-architecture.md), [faq-securite.md](presentation/faq-securite.md) | Disponible |

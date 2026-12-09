# US-001 — Revue de code

| Champ | Valeur |
|---|---|
| US | [US-001 — Publier le dépôt sur GitHub sans fuite](../../../backlog/US-001-publication-depot-github.md) |
| Branche | Revue a posteriori sur `main` (HEAD `7ad8b29`). Livraison d'origine : PR #9 (`795ddf2`), réglages appliqués par `tools/github/configurer-depot.sh` |
| Date | 2026-12-09 |
| Périmètre | `.gitignore`, `.gitleaks.toml`, `tools/github/configurer-depot.sh`, `.github/dependabot.yml`, historique git de `main`, réglages GitHub du dépôt relevés en lecture, [rapport de tests](../tests/US-001-rapport-tests.md) |
| Références | [D10](../../decisions/D10-forge-ci-cd.md) (« Avant le premier envoi vers GitHub », MP8), [devsecops.md](../../processus/devsecops.md) § 4, [PILOTAGE.md](../../PILOTAGE.md) § 7 |
| Hors revue (connu) | Workflow CI, hook pre-commit et protection de `main` : revus dans [US-002](US-002-revue-code.md) |
| Verdict | **Conforme après correction de la majeure** (0 bloquante, 1 majeure, 3 mineures, 1 suggestion) |

## Vérifications exécutées

Aucun appel AWS. Appels GitHub en lecture seule.

| Commande | Résultat |
|---|---|
| `gitleaks git --redact --config .gitleaks.toml --log-opts HEAD .` (historique complet de `main`) | 119 commits analysés, `no leaks found` |
| `git log --format='%an <%ae>\|%cn <%ce>' HEAD \| sort \| uniq -c` | 129 commits : 72 en `Martin Queval <…@users.noreply.github.com>` (auteur et committer), 57 fusions par squash en auteur `…@users.noreply.github.com`, committer `GitHub <noreply@github.com>`. Aucune adresse personnelle |
| `gh api repos/QVL-Collector/collector` | `visibility: public`, `secret_scanning_push_protection: enabled` |
| `gh api …/actions/permissions/workflow` | `default_workflow_permissions: read`, `can_approve_pull_request_reviews: false` |
| `git check-ignore -v --no-index` sur `.env`, `infra/x.tfstate`, `infra/ephemere/terraform.tfstate.backup` | Ignorés (`.gitignore:2`, `:30`, `:31`) |
| `git check-ignore -v --no-index` sur `realm-export.json`, `infra/identite/realm-export.json`, `export/collector-realm.json` | **Aucun n'est ignoré** (voir majeure 1) |
| Recherche de `"secret"` dans le realm versionné `infra/identite/realm-collector.json` | Emplacement `${SECRET_CLIENT_TRANSACTIONS}` seulement (`:268`), conforme à MA1 |
| `shellcheck --severity=warning` (image épinglée de `tools/ci/outils.yml`) sur les scripts de `tools/` | 0 constat |

## Points forts

- **Historique propre et vérifiable** : gitleaks sur l'historique complet reste vert aujourd'hui, et les identités de commit sont toutes en adresse `noreply` (AC1, AC2). La réécriture faite avant la première poussée tient dans la durée.
- **Réglages en code, idempotents et relevables** : `configurer-depot.sh` applique puis relève (`appliquer; relever`, `:210`) ; l'ensemble de règles est mis à jour s'il existe déjà (`:107-114`), ce qui rend le script rejouable. Le relevé en lecture (`--relever`) sert de preuve d'AC4.
- **Jeton manipulé proprement** : lu au moment de chaque appel et passé à `gh` par l'environnement seulement (`api()`, `:38-41`), jamais affiché ni écrit ; portées fines documentées en en-tête (`:9-12`) ; nom de dépôt validé par expression régulière avant tout appel (`:28-31`).
- **Durcissement au-delà de l'AC** : droits par défaut du jeton de la CI en lecture, approbation des PR par Actions interdite, actions limitées à GitHub et à une liste blanche avec épinglage par empreinte imposé (`sha_pinning_required`, `:62-75`), approbation des PR de contributeurs externes (`:76-78`).
- **`.gitignore` large et commenté par famille** : états et plans Terraform, `.env*` avec exception `.env.example`, clés et certificats, `kubeconfig`, identifiants AWS, rapports des outils de CI (`/rapports/`).
- **Constat honnête dans le rapport de tests** : la protection à la poussée ne bloque pas un faux jeton GitHub inexistant ; la conclusion (gitleaks en CI et hook local restent les barrières principales) est juste et a été suivie d'effet par US-002 et US-003.

## Issues

### Bloquantes

Aucune.

### Majeures

1. `.gitignore:1-3` — **AC5 non couvert pour les exports de realm.**
   Constat : AC5 exige qu'un export de realm créé dans le dépôt ne soit pas proposé au suivi. Aucun motif du `.gitignore` ne vise un export de realm : `realm-export.json`, `infra/identite/realm-export.json` et `export/collector-realm.json` sont tous proposés au suivi (`git check-ignore` vide). Le [rapport de tests](../tests/US-001-rapport-tests.md) indique pourtant « Fichiers ignorés » pour les exports de realm ; la preuve a vraisemblablement porté sur un fichier placé dans un `.genere/` de bac à sable, seul dossier ignoré où un tel fichier apparaît. D10 range explicitement les « exports de realm avec secrets de clients » parmi ce qui ne doit jamais entrer dans le dépôt, et un secret de client Keycloak (32 caractères aléatoires) n'est pas garanti d'être reconnu par les règles par défaut de gitleaks.
   Correction : ajouter un motif dédié qui n'atteint pas le realm versionné (`infra/identite/realm-collector.json`, à emplacements `${...}`), par exemple `*realm-export*.json` et `**/export-realm/`, et documenter dans `infra/identite/README.md` que `kc.sh export` écrit dans ce dossier. Rejouer `git check-ignore` sur un export de démonstration et corriger la ligne AC5 du rapport de tests. Dev : devops.

### Mineures

1. `tools/github/configurer-depot.sh:29` — **message d'usage incomplet.** `usage : $0 <proprietaire>/<depot> [--relever]` omet le mode `--cle-env-demo`, pourtant documenté en en-tête (`:7`) et traité par le `case` (`:212`). Correction : `[--relever|--cle-env-demo]`. Dev : devops.

2. `.github/dependabot.yml:2` — **commentaire périmé et écosystèmes absents.** « Les écosystèmes gomod, npm et docker des services s'ajoutent avec le premier module concerné » : quatre services Go, `libs/platform`, `infra/identite` et `web/` existent, mais seuls `github-actions` et `docker-compose` (`tools/ci`) sont déclarés. Les correctifs de sécurité arrivent bien (PR Dependabot ouvertes, `automated-security-fixes` actif), mais aucune mise à jour de version des modules Go, du verrou npm ni des images de base des Dockerfile (`golang`, `distroless`, `node`, `nginx-unprivileged`) n'est proposée. AC4 d'US-001 (actions) reste tenu. Correction : ajouter les entrées `gomod` (`/services/*`, `/libs/platform`, `/infra/identite`), `npm` (`/web`) et `docker` (Dockerfile des services et du front), avec le même `cooldown`, ou retirer la phrase et consigner le choix. Dev : devops.

3. `docs/rapports/tests/US-001-rapport-tests.md`, ligne AC5 — **preuve non reproductible.** La ligne ne précise ni les chemins testés ni la sortie de `git check-ignore`. À corriger avec la majeure 1 en citant les chemins exacts. Dev : testeur.

### Suggestions

- **s1** — `tools/github/configurer-depot.sh:39` : `GH_TOKEN="$(< "$FICHIER_JETON")"` retire les sauts de ligne finaux mais pas un `\r` ; un fichier de jeton enregistré en CRLF sous Windows donnerait un 401 sans message clair. Le fichier actuel n'en contient pas (vérifié par comptage, sans lecture du contenu). `GH_TOKEN="$(tr -d '\r\n' < "$FICHIER_JETON")"` lève le risque. Dev : devops.

## Points contrôlés sans remarque

- AC3 : dépôt créé vide par l'API (`auto_init: false`), historique distant identique au local au moment de la publication ; les 57 commits suivants sont des fusions de PR, conformes à la protection de `main`.
- AC6 : refus `GH013` d'une fausse paire de clés AWS archivé dans le rapport de tests ; détection à la poussée toujours active au relevé du 2026-12-09.
- `.gitleaks.toml` : règles par défaut seules (`useDefault = true`), aucune exclusion ; partagé par le hook pre-commit et la CI.
- Nom d'auteur variable (`Martin Queval` en local, `QUEVAL Martin` sur les fusions GitHub) : adresse identique, sans effet sur AC2.

## Synthèse

| Gravité | Nombre | Dev |
|---|---|---|
| Bloquante | 0 | — |
| Majeure | 1 | devops |
| Mineure | 3 | devops (1, 2), testeur (3) |
| Suggestion | 1 | devops |

Prêt à fusionner : **avec correction** (majeure 1). Le dépôt publié ne contient aucun secret ; l'écart porte sur la garantie préventive d'AC5 pour un futur export de realm.

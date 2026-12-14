# US-009 — Créer et modifier un brouillon d'article

| Champ | Valeur |
|---|---|
| Epic | E3 Mise en vente contrôlée |
| Statut | Livrée ; AC10 prouvé sur AWS le 2026-12-11, AC5 prouvé en CI le 2026-12-14 |
| Sprint | 1 (J4) |
| Engagement | Ferme |
| Estimation | 5 points |
| Dépend de | US-008 |
| Fonction(s) | Back, Front, DevOps (amorçage de la base) |
| Service | Place de marché, Front |
| Critères grille | C3, C8, C2 |
| Exigences | EF-12 (sans photo), ENF-03, ENF-19 |
| Branche | `feat/US-009-brouillon-article-vendeur` |

## Récit

En tant que vendeur, je veux créer un article (titre, description, catégorie, prix, frais de port) et le retrouver dans mon espace, afin de préparer sa mise en vente.

## Critères d'acceptation

### Fonctionnels

- **AC1** — Given un vendeur connecté, When il remplit le formulaire d'article et l'enregistre, Then l'article est créé à l'état « brouillon », révision 1, et apparaît dans la liste « Mes articles ».
- **AC2** — Given un brouillon du vendeur, When il le modifie, Then les changements sont enregistrés et la révision augmente.
- **AC3** — Given le formulaire, When le vendeur choisit une catégorie, Then seules les catégories du jeu de données fictif (source unique) sont proposées.
- **AC4** — Given une saisie invalide (prix négatif ou au-delà du plafond, titre au-delà de la longueur maximale, catégorie inexistante), When elle est envoyée à l'API, Then l'API répond 400 au format Problem Details (RFC 9457) et le formulaire affiche l'erreur.
- **AC5** — Given l'API vendeur de la Place de marché, When la CI s'exécute, Then son OpenAPI `/v1` est validée et publiée dans `contracts/api/`.

### Non fonctionnels

- **AC6 (Autorisation, BP2)** — Given l'API vendeur, When elle est appelée sans jeton, avec un jeton expiré, une signature invalide, un autre émetteur ou une autre audience, Then elle répond 401 ; avec un jeton valide de vendeur, elle répond 200.
- **AC7 (Autorisation, BP5)** — Given un brouillon du vendeur A, When le vendeur B le lit ou le modifie, Then la réponse est 404, sans révéler son existence.
- **AC8 (Autorisation)** — Given un acheteur sans rôle vendeur ou un visiteur, When il tente de créer un article, Then la réponse est 403 (acheteur) ou 401 (visiteur).
- **AC9 (Sécurité)** — Given un corps JSON avec une clé dupliquée ou au-delà de la taille maximale, When il est envoyé, Then il est refusé (400 ou 413).
- **AC10 (Sécurité, données)** — Given chaque `up`, When le Job d'amorçage s'exécute, Then la base `marche` a un rôle de migration et un rôle d'exécution ; le rôle d'exécution ne peut pas créer de table ; une connexion sans TLS est refusée ; le Job et le Secret maître sont supprimés après l'amorçage.
- **AC11 (Accessibilité)** — Given le formulaire, When axe-core l'analyse, Then aucune violation « serious » ou « critical » ; chaque champ a un libellé et ses erreurs sont annoncées.

## Sécurité

| Exigence | Comment l'US la sert | AC |
|---|---|---|
| ES-02, ES-03 | Vérification du jeton par `libs/platform`, rôle vendeur exigé | AC6, AC8 |
| ES-04 | Propriété vérifiée sur chaque objet | AC7 |
| ES-08 | Validation stricte des entrées, requêtes paramétrées | AC4, AC9 |
| ES-38 | Compte de base propre au service, sans privilège | AC10 |

Mesures : MA4, MA6, MD1, MD2, MD3. Frontières : API publique, base.

## Tests attendus

| Type | Outil | Ce qui est prouvé | Fonction |
|---|---|---|---|
| Unitaire back | `go test -race` | AC2, AC4, AC9 | Back |
| Intégration | testcontainers-go (PostgreSQL), Keycloak de compose | AC1, AC6, AC10 | Back |
| Acceptation API | Playwright `request` | AC1 à AC4, AC6 à AC9 | Test |
| E2E et accessibilité | Playwright, axe-core | AC1, AC11 | Test |
| Contrôle propre | Validation OpenAPI | AC5 | DevOps |

## Hors périmètre

- Soumission au contrôle : US-013. Photos : US-020. Revalidation d'un article publié : US-021.

## Décisions liées

- [D04 — Stack](../docs/decisions/D04-stack.md) · [D06 — Authentification](../docs/decisions/D06-authentification-autorisation.md) · [D07 — Données](../docs/decisions/D07-donnees.md)

## Definition of Done

Reprise de [PILOTAGE.md](../docs/PILOTAGE.md) § 5, cochée au fil du circuit.

- [ ] Tous les AC sont couverts par des tests verts en CI (`ci-ok`).
- [ ] Revue de code faite, retours traités.
- [ ] Martin a testé et prononcé « je valide la livraison de la feature ».
- [ ] Documentation touchée à jour.
- [ ] Statut, date de validation et liens des rapports renseignés ci-dessous.
- [ ] Aucune donnée sensible ni credential ajouté au dépôt.

## Suivi

| Étape | Lien / date |
|---|---|
| Rapport de test | [US-009-rapport-tests.md](../docs/rapports/tests/US-009-rapport-tests.md) |
| Rapport de revue de code | [US-009-revue-code.md](../docs/rapports/revues/US-009-revue-code.md) |
| Validation Martin | 2026-12-14 |
| Livraison (PR / merge) | https://github.com/QVL-Collector/collector/pull/14 |

### Session AWS 3 du 2026-12-11

Preuve : [roles-base-2026-12-11T135347Z.txt](../docs/mesures/US-009/roles-base-2026-12-11T135347Z.txt). Premier passage ([roles-base-2026-12-11.txt](../docs/mesures/US-009/roles-base-2026-12-11.txt)) rouge sur des données conformes : la preuve comparait `f`/`t` à des booléens rendus en `false`/`true`, corrigé par [PR #103](https://github.com/QVL-Collector/collector/pull/103). Le second passage a tous ses contrôles verts ; son code de sortie 1 vient du nettoyage du script après les contrôles (`job: unbound variable`), `trap` corrigé par [PR #107](https://github.com/QVL-Collector/collector/pull/107).

| AC | Résultat |
|---|---|
| AC10 | Base `marche` : `marche_migration` propriétaire, `marche_execution` distinct, ni superutilisateur, ni `CREATEDB`, ni `CREATEROLE` ; `CREATE TABLE` refusé au rôle d'exécution (« permission denied for schema public ») ; connexion sans TLS refusée par RDS (`no pg_hba.conf entry ... no encryption`) ; connexion `verify-full` chiffrée en TLSv1.3 ; aucun Job ni Secret `amorcage-base` restant dans le cluster |

AC5 était alors le seul critère sans preuve consignée : voir ci-dessous.

### AC5 — OpenAPI `/v1` validée et publiée par la CI (2026-12-14)

| Preuve | Lien |
|---|---|
| Contrat publié (versionné) | [contracts/api/place-de-marche/v1.openapi.yaml](../contracts/api/place-de-marche/v1.openapi.yaml), aux côtés des autres contrats de [contracts/api/](../contracts/api/) |
| Validation | Job `contrats` de [ci.yml](../.github/workflows/ci.yml), agrégé par `ci-ok` : Redocly CLI 2.91.0 épinglé par empreinte ([outils.yml](../tools/ci/outils.yml)), jeu `recommended-strict` ([redocly.yaml](../contracts/api/redocly.yaml)), un seul écart justifié ([.redocly.lint-ignore.yaml](../contracts/api/.redocly.lint-ignore.yaml)) |
| Publication dans l'exécution | Artefact `contrats-api` (contrats validés, 90 jours) du job `contrats` |
| Garde-fou de dérive | [contrat_routes_test.go](../services/place-de-marche/internal/annonces/api/contrat_routes_test.go), joué par `go test` en CI : chaque route `/marche/v1` enregistrée par `Register` figure au contrat et réciproquement ; chaque opération du contrat est aiguillée par le routeur vers sa route (vérifié en mutation : une route ajoutée ou retirée côté code fait échouer le test) |
| Conformité des réponses | Tests de contrat existants (`openapi3filter`) : [contrat_test.go](../services/place-de-marche/cmd/place-de-marche/contrat_test.go) et suivants |
| Livraison | [PR #111](https://github.com/QVL-Collector/collector/pull/111) |

Corrections du contrat apportées par la validation : `type: object` ajouté aux sept propriétés `nullable` construites par `allOf` (règle `nullable-type-sibling`, sans effet sur les réponses acceptées), descriptions des étiquettes. Aucun écart de route entre le code et le contrat.

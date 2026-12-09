# Audit d'architecture de fin de projet (J6)

| | |
|---|---|
| Date | 2026-12-09 |
| Fonction | Architecture |
| Périmètre | État de `main` au commit `7ad8b29` : services Go, `libs/platform`, `contracts/`, front `web/`, chart `infra/application`, topologie `infra/canal`, CI, `docs/architecture/`, `docs/decisions/` |
| Remplace | Les audits d'architecture des sprints 1 à 3, regroupés en J6 par décision de pilotage du 2026-11-20 ([sprint-3.md](../../backlog/sprints/sprint-3.md), journal) |
| Méthode | Lecture du code et des décisions ; graphe d'imports relevé par `go list` ; aucun appel AWS, aucun `kubectl`, aucune modification de code |

## 1. Synthèse

| Sévérité | Nombre |
|---|---|
| Critique | 0 |
| Important | 3 |
| Mineur | 5 |
| Dettes connues reclassées | 6 |

**Verdict : conforme, avec une documentation à remettre à jour avant la soutenance.** Le code tient les décisions : aucune violation structurelle, aucune couche ou abstraction plaquée. Les trois constats importants portent sur l'écart entre la documentation d'architecture et ce qui tourne réellement. C'est le premier endroit où un jury compare.

### Verdict simplicité

- **Solution la plus simple pour le besoin** : un monolithe modulaire, avec le Contrôle extrait (critère E1). C'était la recommandation de l'architecture dans D02.
- **Écart retenu** : quatre services (option B, P2). Le choix est de Martin, pris en connaissance du surcoût et tracé dans [D02](../decisions/D02-decoupage-applicatif.md) et dans l'[index](../decisions/INDEX.md). C'est une complexité **assumée et justifiée** : isolement du périmètre financier (E3), mise à l'échelle par domaine démontrée par le HPA et KEDA, exigence d'un échange asynchrone. Ce n'est pas un constat à corriger.
- **À l'intérieur de chaque service, le code est simple** : bibliothèque standard, sans framework ni ORM. Les tailles hors tests sont modestes (Contrôle 751 lignes, Interactions 794, Transactions 1 120, Place de marché 5 295, `libs/platform` 3 623). Les paquets de domaine (`annonces`, `comptes`, `notifications`, `commandes`, `regles`) n'importent aucun détail technique. Les interfaces sont déclarées côté consommateur et servent les doublures de test. Il n'y a pas d'hexagonal complet.
- **Complexité retirable sans perte d'exigence** : aucune avant la soutenance. Deux simplifications sont possibles ensuite (constats m1 et m3).

### Axes contrôlés et jugés conformes

| Axe | Preuve |
|---|---|
| Sens des dépendances | `go list` sur les quatre services : les paquets de domaine n'importent rien du dépôt ; les adaptateurs (`api`, `stockage`, `canal`, `marche`) importent le domaine, jamais l'inverse |
| Propriété des données entre services (règle 1) | Une base et deux rôles par service. Le cloisonnement est testé dans les deux sens (`reservation_bout_en_bout_test.go`, AC8 « bases transactions et marche cloisonnées ») |
| Un seul appel synchrone (règle 3) | Seul Transactions appelle un autre service (`internal/commandes/marche/client.go`). Transactions ne dépend ni du canal ni de `contracts/` (`services/transactions/go.mod`) |
| Identités et droits sur le canal (règle 6) | `infra/canal/broker/definitions/10-topologie.json` : `configure` vide pour `marche`, `controle`, `interactions` et `keda` ; écriture et lecture limitées par sujet ; les six files sont de type quorum |
| Réserve XC4 de XP02 | Ne s'applique pas à `libs/platform`. Le consommateur ne remet jamais en file par `Nack` : un échec passager est réessayé dans le processus avec backoff, un rejet part en `.ecartes` (`libs/platform/broker/consumer.go:110-131`, `:161-176`). La CPU du broker est bien à 500m (`infra/canal/values.yaml:11`) |
| Outbox et rejeu (règle 5) | Outbox dans la seule Place de marché, seule émettrice du POC. Rejeu borné par un Job (`infra/application/templates/rejeu.yaml`) |
| Contrats versionnés (règle 8) | Schémas embarqués (`contracts/contracts.go`). Un test par paire : demande et résultat de contrôle (`services/controle/internal/canal/paire_test.go`), décision de publication (`services/interactions/internal/notifications/canal/decisions_test.go`). OpenAPI publique et interne validées sur les réponses réelles (`contrat_test.go`, `reservation_bout_en_bout_test.go`) |
| Stack (D04) | Dépendances directes conformes : `pgx`, `amqp091-go`, `goose`, SDK S3 pour la seule Place de marché. Front en React, MUI, TanStack Query et `oidc-client-ts` |
| Déploiement (D10, D11) | Un namespace par service ; migrations en crochet Helm `pre-install,pre-upgrade` (`infra/application/templates/migrations.yaml:12`) |
| Front | Découpage par fonctionnalité (`features/*/{api,domain,hooks,components}`) : logique dans les hooks, composants de présentation |

## 2. Constats importants

### I1. Règle d'architecture n° 2 non tenue : les frontières de modules ne sont pas vérifiées en CI

- **Où** : [architecture-technique.md:375](../architecture/architecture-technique.md) (« Leurs modules gardent des frontières vérifiées en CI ») et [D02:132](../decisions/D02-decoupage-applicatif.md) (« Les frontières entre modules ne tiennent que si elles sont vérifiées : règle de dépendance contrôlée en CI »).
- **Constat** : aucun contrôle de ce type n'existe. `.golangci.yml:8-14` n'active pas `depguard` ; `tools/ci/verifier-modules.sh` ne fait que `go mod verify` ; aucun test n'inspecte les imports.
- **État réel, relevé pour cet audit** : les frontières sont propres aujourd'hui. Dans la Place de marché, `comptes` n'importe rien. `annonces/stockage` passe par l'interface `SellerAccounts` (`internal/annonces/stockage/postgres.go:163-166`). `reservations` dépend du domaine `annonces`, et `annonces` ne dépend pas de `reservations`. Elles sont propres par discipline, sans garde-fou.
- **Impact** : le document affirme un contrôle qui n'existe pas. Une question du jury sur ce point n'aurait pas de preuve à montrer.
- **Correction, la plus simple d'abord** :
  1. **Avant la soutenance** : corriger la règle 2 en « vérifiées par revue ; graphe relevé le 2026-12-09 par cet audit, § 1 », sans outil nouveau. → `@qvl-dev-ops` (documentation)
  2. **Après la soutenance, en option** : un script de 15 lignes dans `tools/ci/`, qui échoue si `go list -f '{{.ImportPath}} {{.Imports}}'` montre `annonces` → `reservations` ou `comptes` → `annonces`. Il reste préférable à `depguard`, qui demanderait une configuration par paquet. → `@qvl-backend`

### I2. Documents d'architecture périmés sur les statuts et l'historique

- **Où** :
  - [architecture-technique.md:5](../architecture/architecture-technique.md), `:17`, `:416-431` (colonne Statut) et `:535` (point ouvert « verdicts du bac à sable ») présentent encore D03, D05, D06 et D08 comme **Candidate**. L'[index](../decisions/INDEX.md), lignes 12, 14, 15 et 17, les donne **Confirmée** le 2026-11-20.
  - Schémas : [01-vue-logique.md:4](../architecture/schemas/01-vue-logique.md), [02-vue-aws.md:4](../architecture/schemas/02-vue-aws.md), [04-flux-mise-en-vente.md:4](../architecture/schemas/04-flux-mise-en-vente.md), [05-securite.md:4](../architecture/schemas/05-securite.md), avec le même statut Candidate.
  - L'historique s'arrête à la v1.0 du 2026-10-26 (`:552`), alors que `:445` intègre le complément D03 du 2026-12-07. Le document a été modifié sans changement de version.
- **Impact** : le schéma d'architecture est le livrable demandé par la consigne (§ 1.2.1). Un lecteur conclut que les plateformes ne sont pas confirmées, alors que les verdicts XP01 à XP03 sont rendus et tracés.
- **Correction** : passer le document en **v1.1**. Statuts « Confirmée (XPnn, 2026-11-20) » ; réserves de XP02 citées (CPU du broker, XC4) ; point ouvert du bac à sable fermé ; ligne d'historique ajoutée ; en-têtes des quatre schémas alignés. Travail de 30 minutes, sans décision nouvelle. → `@qvl-dev-ops` (documentation), relecture par l'architecture

### I3. La capacité décrite contredit le chart et l'IaC, donc ce que la démonstration montrera

- **Où** :
  - [architecture-technique.md:446](../architecture/architecture-technique.md) : « nœuds par le Cluster Autoscaler (2 à 4). Transactions, **Interactions**, Keycloak et RabbitMQ : une instance » ; `:422` : « node group géré t3.medium (2 à 4) ».
  - [02-vue-aws.md:31](../architecture/schemas/02-vue-aws.md) : « 2 à 4 nœuds » ; `:33` : front sans mise à l'échelle ; `:36` : « Interactions, 1 ».
- **Réel** :
  - `infra/ephemere/variables.tf:124-138` : 3 nœuds au plancher et au départ, 4 au plus (complément D03 du 2026-12-07).
  - `infra/application/values.yaml:86-90` : **KEDA sur Interactions, 1 à 2** (US-033 AC2).
  - `infra/application/values.yaml:107-110` : **HPA sur le front, 2 à 6**.
  - La phrase `:445` du même document dit d'ailleurs « 3 nœuds au repos » : la section se contredit elle-même.
- **Impact** : pendant la démonstration, le jury verra deux pods Interactions et trois nœuds au repos. Le schéma qu'on lui aura montré dit l'inverse.
- **Correction** : aligner `:422`, `:446` et le schéma 02 sur le chart (nœuds 3 à 4 ; Interactions KEDA 1 à 2 ; front HPA 2 à 6), dans la même v1.1 que I2. Le chart n'est pas à toucher : il fait foi. → `@qvl-dev-ops`

## 3. Constats mineurs

### m1. « Trace exemplaire Jaeger » annoncée mais impossible avec le code actuel

- **Où** : [architecture-technique.md:491](../architecture/architecture-technique.md) (« une trace exemplaire est capturée avec Jaeger en local ») ; [D09:288](../decisions/D09-observabilite.md) (« OTLP déjà émis ») ; [D09:110](../decisions/D09-observabilite.md) (traces exportées en OTLP).
- **Constat** : aucun exportateur OTLP dans le dépôt. Le fournisseur de traces est construit sans exportateur et avec `NeverSample` (`libs/platform/logging/trace.go:22`). Il sert seulement à fabriquer et propager un `traceparent` W3C, recopié dans les journaux. Aucune trace ne sort du processus. Aucune trace Jaeger n'est archivée dans `docs/mesures/`.
- **Impact** : une affirmation du dossier qu'on ne peut pas prouver. Côté simplicité, la moitié « traces » du SDK OpenTelemetry ne sert qu'à produire un identifiant, et l'identifiant de corrélation existe déjà.
- **Correction, la plus simple** : retirer la phrase de `:491` et de D09, ou la remplacer par « contexte de trace W3C propagé et journalisé, sans export ; traces exportées en V1 ». Ne pas ajouter Jaeger à J-2. → `@qvl-dev-ops`

### m2. Le module « réservations » n'est pas décrit par la documentation

- **Où** : [architecture-technique.md:353](../architecture/architecture-technique.md) place « disponibilité et réservation à échéance » **dans** le module Annonces. Le code en fait un paquet frère, `services/place-de-marche/internal/reservations`, qui écrit la table `article` d'Annonces (`internal/reservations/stockage/postgres.go:29-35`, `UPDATE article SET reservation_id, reserve_jusqu_a, reserve_par`). Le prédicat « réservé maintenant » est partagé par le paquet `internal/disponibilite`, qui contient une seule constante.
- **Impact** : faible. C'est le mécanisme R1 de D07 (mise à jour conditionnelle), voulu. Mais si la règle 2 était outillée (I1), ce partage de table entre deux « modules » serait signalé.
- **Correction** : une phrase dans § 5.1 : « la réservation est un sous-module d'Annonces, qui partage la table `article` (D07, R1) ». Pas de déplacement de code. → `@qvl-dev-ops`

### m3. Faux back-end de démonstration livré dans le front de production

- **Où** : `web/src/app/createAppServices.ts:47-52` construit les **six** clients (catalogue, vendeur, admin, notifications, commandes, photos) à partir de `config.catalogue.source` (`'api' | 'demo'`, `web/src/config/runtimeConfig.ts:6`). Les implémentations `demo*` font 1 291 lignes sous `web/src/features/*/api/` et partent dans l'image en morceaux chargés à la demande. Le Helm force `"api"` (`infra/application/templates/front.yaml:8`). `web/public/config.json` vaut `"demo"` pour le poste, et les tests Playwright s'en servent (`web/e2e/support/collector.ts:14`).
- **Impact** : ce sont deux implémentations du comportement du back à maintenir, avec un risque de dérive. Le nom `catalogue.source` pilote bien plus que le catalogue. Ce n'est pas une faille : la valeur déployée est figée par le chart.
- **Correction, après la soutenance** : renommer `catalogue.source` en `source` ; à terme, déplacer les faux clients dans `web/e2e/support` (interception `page.route`) pour ne plus les embarquer. → `@qvl-dev-frontend`

### m4. `tools/README.md` : deux lignes en double, un tableau cassé

- **Où** : `tools/README.md:18` répète `up-flux.sh` (déjà en `:10`), `:19` répète `demo.sh` (déjà en `:14`). La ligne `:19` contient des `|` non échappés (`k3d|aws`), ce qui casse le rendu du tableau.
- **Correction** : supprimer les lignes 18 et 19. → `@qvl-dev-ops`

### m5. Liens d'audit morts dans les fichiers de sprint

- **Où** : `backlog/sprints/sprint-1.md:127`, `sprint-2.md:115` et `sprint-3.md:135` pointent vers `docs/audits/sprint-N-architecture.md`, qui n'existeront pas : les audits ont été regroupés en J6.
- **Correction** : faire pointer ces lignes vers ce fichier. → `@qvl-dev-ops`

## 4. Dettes connues : classement

Ces dettes sont déjà tracées. Elles sont seulement classées ici, avec ce qu'il faut faire et quand.

| Dette | Où | Classement | Avant la soutenance ? | Qui |
|---|---|---|---|---|
| **Re-vérification de la photo (US-020, AC8 CSP)** après la PR #74 | `backlog/US-020-photo-securisee.md:95` | **Important** : un AC de sécurité n'est pas prouvé sur l'environnement réel ; le code est corrigé, la preuve manque | **Oui**, au début de la prochaine session AWS : relever l'en-tête `img-src` servi, et afficher une photo publiée | `@qvl-testeur`, `@qvl-dev-ops` |
| **Événements Keycloak (MO6)** : connexion et administration non journalisés dans le groupe d'audit | [D09:233](../decisions/D09-observabilite.md) ; `docs/rapports/tests/US-014-rapport-tests.md:223` (« Non couvert ») | **Important** pour la V1 (ES-23, ES-10). Pour le POC, c'est un écart à déclarer | Si ce n'est pas fait en J6 : **l'ajouter au tableau des écarts** § 9.8 de l'architecture, pour ne pas laisser croire que MO6 est tenu | `@qvl-dev-ops` (realm, Fluent Bit) |
| **Tests Go de la Place de marché à `-timeout 25m`** | `.github/workflows/ci.yml:243` | **Important, après la soutenance**. Cause racine relevée par cet audit : le **banc d'intégration de tout le système** vit dans `services/place-de-marche/cmd/place-de-marche`, avec 43 fichiers et 14 458 lignes de tests en `package main`. Il compile les binaires du Contrôle, de Transactions et d'Interactions (`services_test.go:105-127`). D'où la durée, la dette DT-05 (Transactions prouvé par le banc d'un autre service), et la règle qui relance la Place de marché à chaque changement d'un autre service (`tools/ci/changements.sh:94-98`) | Non : ça marche, et déplacer 14 000 lignes à J-2 est un risque inutile | `@qvl-backend` : déplacer le banc multi-services dans un module `tests/integration` (le dossier `tests/acceptance/` existe déjà, vide), avec son propre job ; la Place de marché garde ses tests propres |
| **Compteur `canal_messages_ecartes_total` non initialisé (US-015)** : le premier écart d'une série ne déclenche pas `CanalMiseALEcartParConsommateur` | `libs/platform/broker/metrics.go:25`, `:29` ; revue `docs/rapports/revues/US-014-015-devops-revue-code.md:62` | **Mineur** (observabilité ; l'écart reste journalisé et visible dans Grafana) | Facultatif. Correctif le plus simple : ajouter 0 au compteur pour chaque motif au démarrage du consommateur, plutôt que de compliquer la règle PromQL | `@qvl-backend` |
| **`statusRecorder` en double** | `libs/platform/logging/middleware.go:36-58` et `libs/platform/metrics/middleware.go:70-91` | **Mineur** (DRY, copie exacte, aucun effet fonctionnel) | Non | `@qvl-backend` : un seul type dans `libs/platform/httpserver`, utilisé par les deux middlewares |
| **Prometheus en version candidate** | `infra/observabilite/tiers/supervision.yaml:104` (`v3.17.0-rc.0-distroless`) | **Mineur**, choix tracé de Martin (seule version corrigée) | Non, sauf sortie de la 3.17.0 avant J7 | `@qvl-dev-ops` : repasser en stable par empreinte dès la sortie |

Les dettes DT-01 à DT-05 (indicateurs, couverture, duplication, tests Vitest instables, tests de Transactions) restent tracées dans les fichiers de sprint ; cet audit ne les reprend pas.

## 5. Observations, sans correction demandée

- **Paquet de détection des coordonnées en V1** : [architecture-technique.md:543](../architecture/architecture-technique.md) prévoit que « le paquet Go du Contrôle [sera] importé par Interactions en V1 ». Ce paquet est sous `services/controle/internal/coordonnees` : Go interdit d'importer un paquet `internal` depuis un autre module. Il faudra le sortir de `internal` (ou le mettre dans `libs/`) le jour de la messagerie. Rien à faire dans le POC.
- **Code de `libs/platform` à un seul consommateur** : `outbox` (Place de marché) et `serviceclient` (Transactions). C'est acceptable : D04 range les jetons et le canal dans `libs/platform`, et l'outbox servira aux événements de commande de Transactions en V1. Il ne faut pas en ajouter d'autres sans second consommateur.
- **Files quorum sur un broker à une réplique** : elles n'apportent aucune réplication. Elles sont gardées pour la limite de livraisons et la mise à l'écart native. L'écart « broker sans volume » est déjà déclaré (§ 9.8).

## 6. Points que le jury risque d'attaquer, et réponse argumentée

| Question probable | Réponse | Appui |
|---|---|---|
| « Quatre microservices pour un POC, ce n'est pas de la sur-architecture ? » | Si, par rapport au besoin du seul POC, et l'architecture l'a écrit : elle recommandait un monolithe modulaire. Martin a retenu B pour isoler la finance (E3), mettre à l'échelle par domaine et montrer l'architecture cible ; le surcoût est accepté et tracé. La complexité est restée **entre** les services, pas dedans : bibliothèque standard, moins de 1 200 lignes pour trois des quatre services, aucune couche inutile | D02, INDEX ; § 1 de cet audit |
| « Une seule instance RDS : ce n'est pas une base par service » | Une base et deux rôles (migration, exécution) par service, dans une instance pour le coût. Un service ne peut pas lire la base d'un autre, et c'est **testé** dans les deux sens | D07 ; `reservation_bout_en_bout_test.go` (AC8) |
| « Votre appel synchrone couple deux services » | Un seul, justifié par l'atomicité de la disponibilité. Il est authentifié par deux jetons, absent de l'ALB, et ses pannes sont décrites : Place de marché arrêtée, réservation refusée ; Transactions arrêté, rien d'autre n'est affecté | Architecture § 4.3, règle 3 |
| « RabbitMQ sans disque : vous perdez des messages ? » | L'outbox reste en base, avec un rejeu borné ; le filet relance les articles restés « en contrôle » ; fermé par défaut, un article non contrôlé n'est jamais publié. Démontré par US-024 et US-029 | D05, § 9.8 ; `rejeu.yaml` |
| « La charge a été tirée depuis le cluster, pas depuis le poste comme le dit D13 » | Le tir de la session 2 était dans le cluster (`source cluster`). L'AC1 d'US-016, tiré depuis le poste, reste à jouer, et le backlog le dit. **À rejouer en session 3** ; sinon, l'assumer explicitement : D13 écarte ce mode parce qu'il fausse le HPA | `backlog/US-016-montee-en-charge-catalogue.md` ; D13:338 |
| « Les frontières de modules sont-elles vérifiées en CI ? » | Pas outillées (I1). Elles sont tenues et vérifiées par cet audit (graphe `go list`). Il faut corriger la règle 2 du document **avant** qu'on pose la question | I1 |
| « Tous vos pods partagent `LabRole` » | C'est une contrainte du Learner Lab, déclarée. Elle est compensée par l'IMDS réservée par politique réseau aux seuls pods qui en ont besoin, et par des identités propres sur le canal et dans Keycloak. La cible V1 est une identité par service | § 9.8 ; D03 MS3 |
| « Le schéma dit une instance d'Interactions, j'en vois deux » | À éviter en corrigeant I3 avant la soutenance | I3 |

## 7. Suggestions d'outils

Aucune. Les seules corrections proposées sont de la documentation et, après la soutenance, un script de quinze lignes (I1). Ajouter `depguard`, Jaeger ou un nouvel outil de test à J-2 ajouterait du risque sans enlever de complexité.

## 8. Plan d'action recommandé

| Ordre | Action | Quand | Qui |
|---|---|---|---|
| 1 | Architecture v1.1 et quatre schémas : statuts (I2), capacité (I3), règle 2 (I1), trace (m1), réservation (m2), écart MO6 si ouvert | J6, avant la répétition | `@qvl-dev-ops` |
| 2 | Re-vérifier la CSP des photos (US-020 AC8) | Prochaine session AWS | `@qvl-testeur` |
| 3 | `tools/README.md` (m4), liens de sprint (m5) | J6 | `@qvl-dev-ops` |
| 4 | Déplacer le banc multi-services dans `tests/integration`, puis script de frontières, `statusRecorder`, compteur des écarts, front `source` | Après la soutenance | `@qvl-backend`, `@qvl-dev-frontend` |

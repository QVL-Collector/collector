# Rapport de tests — US-015 Métriques et tableaux de bord de la plateforme

## Back

| Champ | Valeur |
|---|---|
| US | [US-015](../../../backlog/US-015-metriques-tableaux-de-bord.md) |
| Branche | `feat/US-015-metriques-tableaux-de-bord` (non commitée) |
| Date | 2026-11-23 |
| Fonction | Test |
| Périmètre | Partie back : **AC1 côté services** (débit, latence, erreurs par route et longueur des files exposés par chaque service sur un port de métriques distinct) et **AC5 côté service** (le port de métriques n'est jamais le port public). `libs/platform/metrics`, `ADRESSE_METRIQUES`, instruments du canal et de l'outbox, branchement dans Place de marché, Contrôle, Interactions et Transactions |
| Hors périmètre | AC1 « When Prometheus les relève » (collecte réelle), AC2 (Grafana), AC3 (règles d'alerte), AC4 (export CSV), AC5 infra (`ClusterIP`, ALB, mot de passe Grafana) : **reportés (DevOps/AWS)** |
| Outils | `go test`, testcontainers-go (PostgreSQL, RabbitMQ, Keycloak pour le banc de Transactions), services construits et **lancés en processus** (`serve`) sur des adresses libres, relevé `GET /metrics` analysé au format d'exposition Prometheus |
| Verdict | **Tous les AC du périmètre back sont couverts et conformes** ; aucune anomalie. Une observation sur l'isolation des tests (voir plus bas) |

### Méthode

Scénarios dérivés de AC1 et AC5, étiquetés `US015…`, au format Given/When/Then dans le nom des tests. Le relevé de métriques est lu comme le ferait Prometheus : `GET /metrics` sur `ADRESSE_METRIQUES`, analyse ligne à ligne du format texte. Trois niveaux :

- **Unitaire** (`libs/platform/metrics`) : une API d'essai (`ServeMux` réel, chaîne `logging.Middleware` → `metrics.Middleware` → `httpserver.Recover`) et le gestionnaire retourné par `metrics.Install`.
- **Bout en bout en processus** : Place de marché, Interactions, Contrôle et Transactions construits (`go install`) puis lancés en `serve` avec quatre adresses distinctes (API, interne, santé, métriques). Les requêtes passent par les vrais ports ; les messages par un vrai RabbitMQ (topologie du dépôt).
- **Bancs existants** : `ADRESSE_METRIQUES` libre ajoutée à chaque lancement de `serve` (bloquant levé).

Correspondance AC → besoin mesuré :

| AC1 demande | Preuve |
|---|---|
| Débit | `http_server_request_duration_seconds_count` incrémenté de exactement 1 par requête |
| Latence p95 | histogramme `_bucket` avec limites resserrées (dont `le="0.5"` et `+Inf`), `_sum` |
| Taux d'erreurs par route | étiquettes `http_route` (modèle) et `http_response_status_code` (401, 404, 500, 503 comptés) |
| Longueur des files | `outbox_non_publies`, `outbox_plus_ancien_non_publie_age_seconds`, `canal_messages_{publies,consommes,ecartes}_total` par file |

### Livrables de test

| Fichier | Contenu |
|---|---|
| `libs/platform/metrics/metrics_us015_test.go` | 13 tests unitaires (voir AC1, AC5) |
| `services/place-de-marche/cmd/place-de-marche/metriques_releve_test.go` | Relevé et analyse de `/metrics`, assertions communes (routes paramétrées, aucune donnée identifiante, ports sans métriques, 404 hors `/metrics`) |
| `services/place-de-marche/cmd/place-de-marche/metriques_us015_test.go` | `TestUS015MetriquesDeLaPlaceDeMarche` : 12 scénarios, Place de marché lancée en processus |
| `services/place-de-marche/cmd/place-de-marche/metriques_controle_transactions_us015_test.go` | `TestUS015MetriquesDuControle` (5 scénarios), `TestUS015MetriquesDeTransactions` (3 scénarios, banc Keycloak d'US-030) |
| `services/interactions/cmd/interactions/metriques_releve_test.go` | Relevé de `/metrics` (copie du paquet Place de marché, paquets distincts) |
| `services/interactions/cmd/interactions/metriques_us015_test.go` | `TestUS015MetriquesDInteractions` : 7 scénarios, Interactions lancé en processus |
| Bancs modifiés (bloquant) | `ADRESSE_METRIQUES` libre ajoutée : `place-de-marche/…/services_test.go` (Place de marché en processus de test, Contrôle), `reservation_banc_test.go` (Transactions, Place de marché sur Keycloak), `reservation_duree_config_test.go`, `notification_vendeur_test.go` (Interactions), `interactions/…/banc_test.go` ; champs `metriques` ajoutés à `processusControle`, `processusTransactions` et `serviceInteractions` (avec `gestion`) |

### AC1 — Métriques exposées sur un port distinct

| Scénario | Attendu (AC) | Réel | Statut |
|---|---|---|---|
| Unitaire — 3 GET sur `/essai/articles/{id}` avec 3 UUID | +3 sous `http_route="/essai/articles/{id}"`, aucun UUID exposé | +3, aucun UUID | OK |
| Unitaire — 50 identifiants différents (cardinalité) | une seule série pour la route | une seule série | OK |
| Unitaire — méthode `BREW` | comptée sous `_OTHER`, `BREW` jamais exposé | `_OTHER`, `BREW` absent | OK |
| Unitaire — méthode `DELETE` | conservée telle quelle | `DELETE` | OK |
| Unitaire — panique interceptée | réponse 500 et comptée en `500` | 500, +1 sous `500` | OK |
| Unitaire — 2 réponses 503 (taux d'erreurs par route) | +2 sous la route et le code 503, identifiant absent | +2, identifiant absent | OK |
| Unitaire — chemin sans route `/inexistant/client-<uuid>` | 404 compté, chemin brut jamais exposé | 404 compté, chemin absent | OK |
| Unitaire — histogramme de latence | limites dont `0.5` et `+Inf` (au moins 5), `_sum` présent | limites présentes dont `0.5` et `+Inf`, `_sum` présent | OK |
| Unitaire — étiquettes HTTP | seulement méthode, route, code (+ portée OTel, `le`) | conforme | OK |
| Unitaire — compteur créé par `metrics.Counter` sur le fournisseur global | +2 exposé en `_total` | +2 | OK |
| Unitaire — identité du service | `target_info{service_name=…}` | présent | OK |
| Place de marché — 2 créations puis 2 lectures d'article | +2 GET 200 sous une route modèle (`{…}`), POST 201 comptés | +2, route paramétrée, POST comptés | OK |
| Place de marché — lecture d'un article inconnu | +1 GET 404 sous la route modèle | +1 | OK |
| Place de marché — API interne `POST /interne/v1/articles/<uuid>/reservations` sans jeton | comptée sous une route modèle `/interne/…{…}` avec son code | comptée, route paramétrée | OK |
| Place de marché — soumission d'un article | `canal_messages_publies_total{echange="controle.demandes"}` incrémenté par le relais | incrémenté | OK |
| Place de marché — outbox vidée | `outbox_non_publies` = 0 et âge = 0 | 0 et 0 | OK |
| Place de marché — résultat valide du Contrôle | `canal_messages_consommes_total{file="pdm.resultats-controle"}` +1 | +1 | OK |
| Place de marché — résultat publié par `admin-canal` | `canal_messages_ecartes_total{motif="emetteur_inattendu"}` +1 | +1 | OK |
| Place de marché — résultat tronqué | `canal_messages_ecartes_total{motif="refuse_par_le_traitement"}` +1 | +1 | OK |
| Place de marché — broker arrêté (relais bloqué), article soumis | `outbox_non_publies` ≥ 1, âge > 0 puis **croît** de ~3 s en 3 s | 1 ; âge 3,02 s à la 2e lecture (croissance ≥ 2 s) ; `outbox_relances_total` = 0 | OK |
| Contrôle — demande non conforme publiée par `marche` | `canal_messages_ecartes_total{file="controle.demandes",motif="refuse_par_le_traitement"}` +1 | +1 | OK |
| Contrôle — demande publiée par `admin-canal` | `…{motif="emetteur_inattendu"}` +1 | +1 | OK |
| Transactions — 2 `GET /commandes/<uuid>` sans jeton | +2 GET 401 sous une route modèle, identifiants absents | +2, route paramétrée | OK |
| Interactions — liste du vendeur (200) puis sans jeton (401) | +1 par code sous `/interactions/v1/notifications`, sans la requête brute (`?taille=50`) | +1 et +1, route sans requête | OK |
| Interactions — décision valide de `marche` | `canal_messages_consommes_total{file="interactions.publication-decidee"}` +1 | +1 | OK |
| Interactions — décision publiée par `admin-canal` | `…ecartes_total{motif="emetteur_inattendu"}` +1 | +1 | OK |
| Interactions — décision tronquée | `…ecartes_total{motif="refuse_par_le_traitement"}` +1 | +1 | OK |
| Place de marché, Contrôle, Transactions, Interactions — données personnelles | aucun sujet de vendeur, identifiant d'article, de commande ou de message, ni titre d'article dans le relevé ; aucun UUID en valeur d'étiquette | aucun | OK |

Non couvert en boîte noire : `canal_messages_relances_total` (échec transitoire du traitement non provocable depuis l'extérieur) et `outbox_relances_total` (resté à 0 broker arrêté : le relais ne tente pas de lot sans connexion) ; ces deux compteurs ne sont pas exigés nommément par l'AC1, la longueur des files l'est et est prouvée.

### AC5 (côté service) — Port de métriques jamais sur le port public

| Scénario | Attendu (AC) | Réel | Statut |
|---|---|---|---|
| Unitaire — gestionnaire de métriques sur `/`, `/sante`, `/disponibilite`, `/metrics/`, `/metrics/x`, `/metricsx`, route d'API | 404 | 404 | OK |
| Unitaire — `POST`, `PUT`, `DELETE /metrics` | jamais de métriques servies | refusés, rien servi | OK |
| Place de marché — `GET /metrics` sur les ports API, interne et santé | pas de métriques | aucune | OK |
| Place de marché — port de métriques : `/`, `/sante`, `/disponibilite`, `/marche/v1/categories`, route d'articles | 404 | 404 | OK |
| Contrôle — `GET /metrics` sur le port de santé ; port de métriques hors `/metrics` | pas de métriques ; 404 | conforme | OK |
| Transactions — `GET /metrics` sur les ports API et santé ; port de métriques hors `/metrics` | pas de métriques ; 404 | conforme | OK |
| Interactions — `GET /metrics` sur les ports API et santé ; port de métriques hors `/metrics` | pas de métriques ; 404 | conforme | OK |

### AC2, AC3, AC4, AC5 (infra)

Reportés (DevOps/AWS) : Grafana et ses tableaux de bord, règles d'alerte (`.ecartes`, outbox non publiée), export CSV, inventaire `ClusterIP`/ALB et durcissement de Grafana. Les métriques nécessaires à AC3 existent côté service (`canal_messages_ecartes_total`, `outbox_plus_ancien_non_publie_age_seconds` qui croît relais arrêté) ; l'alerte elle-même reste à prouver.

### Bloquant traité — collisions sur `:9091`

Sans `ADRESSE_METRIQUES`, chaque `serve` lancé par un banc écoutait sur `:9091` (défaut) : deux services du même banc (Place de marché et Contrôle, Place de marché et Transactions) ou deux bancs successifs se disputaient le port. Une adresse libre (`adresseLibre(t)`) est désormais posée partout où `ADRESSE_GESTION` l'était : 7 lancements dans 5 fichiers.

### Observation (hors AC, non bloquante) — `metrics.Install` appelé deux fois dans un même processus

Constat d'exécution : quand un test lance `serve` **dans le processus de test** après un autre `serve` déjà lancé dans ce même processus (cas des bancs en processus de la Place de marché et d'Interactions), le second service expose bien l'histogramme HTTP mais **aucune série `canal_messages_*`** : décision consommée et messages écartés non mesurés en 20 s (Interactions : 3 scénarios en échec ; Place de marché : 4). Lancé seul, ou en processus séparé, tout est mesuré. Les instruments du canal restent liés au premier fournisseur installé.

- Impact production : nul, un seul `serve` par processus (un pod).
- Impact tests : les bancs US-015 lancent donc les services **en processus séparé** (binaire construit), ce qui est aussi plus proche du déploiement.
- Suggestion aux devs (`@qvl-backend`) : si l'on veut des tests en processus fiables, que les instruments du canal suivent le fournisseur courant, ou documenter la contrainte « un `Install` par processus » dans le README de `metrics`.

### Résultats d'exécution

| Commande | Résultat | Durée |
|---|---|---|
| `go test ./metrics/ -count=1` (`libs/platform`) | `ok`, 13 tests PASS | 3 s |
| `go test ./cmd/place-de-marche/ -run TestUS015 -v` (première passe, Place de marché en processus de test) | Contrôle 5/5 PASS, Transactions 3/3 PASS ; Place de marché 8/12 : 4 scénarios du canal non mesurés après un `serve` antérieur dans le processus (observation ci-dessus) | 334 s |
| `go test -run 'TestUS015MetriquesDeLaPlaceDeMarche$' -v` (seul) | 12/12 PASS | 38 s |
| `go test ./... -count=1` (`services/interactions`), banc en processus de test | `TestUS015MetriquesDInteractions` 3 FAIL (même observation) ; seul : 7/7 PASS | 145 s |
| `go test ./... -count=1` (`services/interactions`), banc **en processus séparé** (code final) | `ok` dans les 2 paquets testés, 0 échec | 93 s |
| `go test ./... -count=1` (`libs/platform`) | `ok` dans tous les paquets testés, 0 échec | 15 s |
| `go test ./... -count=1` (`services/transactions`) | `ok` dans 4 paquets, 0 échec | 9 s |
| `go test ./... -count=1` (`services/controle`) | `ok` dans 3 paquets, 0 échec | 6 s |
| `go test ./... -count=1 -timeout 60m` (`services/place-de-marche`), code final | `ok` dans les 2 paquets testés (`cmd/place-de-marche`, `internal/config`), 0 échec, dont les 3 tests `TestUS015…` et tous les bancs modifiés | 1413 s |
| `gofmt -l` (5 modules) | aucun fichier | — |
| `go vet ./...` (5 modules) | 0 problème | — |
| `golangci-lint run --config <racine>/.golangci.yml ./...` (5 modules) | 0 issue (premier jet : 1 `errcheck`, 1 `gocognit`, 1 `unused`, 1 `gosec` G204, corrigés dans les tests) | — |
| Conteneurs | Arrêtés et supprimés par testcontainers | — |

### Verdict

Tous les AC du périmètre back (AC1 côté services, AC5 côté service) sont couverts et conformes. Aucune anomalie. AC2, AC3, AC4 et AC5 infra : reportés (DevOps/AWS).

## DevOps

| Champ | Valeur |
|---|---|
| US | [US-015](../../../backlog/US-015-metriques-tableaux-de-bord.md) |
| Branche | `feat/US-014-015-observabilite-plateforme` (non commitée, hors fusion de `main`) |
| Date | 2026-12-07 |
| Fonction | DevOps |
| Périmètre | `kube-prometheus-stack` allégé (Prometheus, Grafana, kube-state-metrics, opérateur), relevés `PodMonitor` des services (9091) et du broker (15692), 12 règles d'alerte, 3 tableaux versionnés, durcissement de Grafana, export CSV ([infra/observabilite](../../../infra/observabilite/README.md)) |
| Environnement prouvé | k3d dédié `k3d-collector-us014` (k3s 1.35.5, 1 serveur, 2 agents) ; application par `up-flux.sh --sans-flux --images-locales`, images construites depuis cette branche **augmentée du code de la PR #57** (métriques non encore fusionnées dans `main`, conflits `go.mod`/`go.sum` résolus hors dépôt par `go mod tidy`, OpenTelemetry v1.47.0) ; cluster supprimé ensuite |
| Outils | `bash tools/controle-observabilite.sh --contexte <ctx> --valeurs k3d\|aws [--ecartes]`, `bash tools/tests/alertes.sh` (promtool), `bash tools/export-mesures.sh` |
| Verdict | **Prouvé localement** : AC1, AC2, AC3 (`.ecartes` en conditions réelles, outbox par promtool), AC4 (script), AC5 (hors ALB) ; **à prouver sur AWS** : mêmes contrôles sur EKS, AC5 côté ALB, AC4 après un vrai tir |

### Résultats (k3d, 2026-12-07)

| AC | Contrôle | Attendu | Réel | Statut |
|---|---|---|---|---|
| AC1 | `US-015-AC1-cibles` | Port `metriques` des 4 services et 15692 du broker relevés | Cibles `up` : place-de-marche, controle, interactions, transactions, broker `/metrics` et `/metrics/detailed` | OK local |
| AC1 | `US-015-AC1-series` | Débit, latence (histogramme), outbox, files, HPA, nœuds, CPU | 8 familles non vides : `http_server_request_duration_seconds_count` et `_bucket`, `outbox_non_publies`, `outbox_plus_ancien_non_publie_age_seconds`, `rabbitmq_detailed_queue_messages_ready`, `kube_horizontalpodautoscaler_status_current_replicas`, `kube_node_info`, `container_cpu_usage_seconds_total` | OK local |
| AC2 | `US-015-AC2-tableaux`, `US-015-AC2-source` | Tableaux versionnés chargés, Grafana lit Prometheus par `port-forward` | `collector-experience` (débit, p95, erreurs par route), `collector-echelle` (HPA, nœuds, pods en attente, CPU, mémoire), `collector-canal` (files, `.ecartes`, outbox) ; source `prometheus` joignable | OK local |
| AC3 | `US-015-AC3-regles` | Règles versionnées chargées | 12 règles | OK local |
| AC3 | `US-015-AC3-ecartes` : message non conforme publié par `admin-canal` dans `controle.demandes` | `CanalMessageEcarte` active dans Grafana en moins de 2 min | Active en **37 s** (API Grafana, source Prometheus) ; file `.ecartes` vidée ensuite | OK local |
| AC3 | `tools/tests/alertes.sh` (promtool) : outbox bloquée, âge qui croît de 15 s par relevé | `OutboxNonPubliee` en moins de 2 min, aucune alerte si l'outbox se vide | Active à 1 min 45 ; muette sur une outbox publiée ; `.ecartes` active 30 s après l'entrée | OK |
| AC4 | `export-mesures.sh` sur 15 min | Un CSV par indicateur | 12 CSV (`horodatage_utc;serie;valeur`, pas de 15 s) | OK local (sans tir) |
| AC5 | `US-015-AC5-clusterip` | Prometheus, Grafana en `ClusterIP`, aucun Ingress | Tous les Services de `observabilite` et `journaux` en `ClusterIP` | OK local |
| AC5 | `US-015-AC5-prom-operator`, `-anonyme`, `-inscription`, `-mot-de-passe` | `admin/prom-operator` refusé, anonyme et inscription désactivés, mot de passe tiré à chaque `up` | 401, 401, 401 ; réglages `false false false` (anonyme, inscription, greffons) ; Secret `grafana-admin` de 48 caractères hex, hors valeurs Helm | OK local |
| MO9 | `kubectl auth can-i list secrets -A` | Refusé à Prometheus et kube-state-metrics | `no`, `no` (collecteurs de kube-state-metrics sans Secrets ni ConfigMaps) | OK |
| MO1 | IMDS depuis `observabilite` | Fermée | `sortie-sans-imds.jq` vrai | OK |

Empreinte mesurée au repos (k3d, `kubectl top`, avant le retrait des sidecars) : Prometheus 206 Mio, Grafana 314 Mio et deux sidecars 77 Mio chacun, kube-state-metrics 16 Mio, opérateur 18 Mio : ≈ 0,7 Gio et 4 pods (plus un Fluent Bit par nœud, US-014). Grafana 13 a été tué à 256 Mio (OOMKill au premier démarrage) : limite portée à 512 Mio.

### Autres vérifications

| Commande | Résultat |
|---|---|
| `helm lint infra/observabilite`, `helm lint infra/application` (AWS), `helm lint infra/canal` | 0 échec |
| shellcheck `--severity=warning` (scripts ajoutés et `up.sh`) | 0 constat |
| `bash tools/tests/*.sh` | Tous verts (dont `alertes.sh`, nouveau) |
| `trivy.sh config infra infra` | 0 bloquant |

### Retours de revue (2026-12-07)

Rejoué sur un k3d dédié `k3d-collector-us014` (k3s 1.35.5, 1 serveur, 2 agents), application par `up-flux.sh --sans-flux --images-locales`, images construites depuis `main` (`23555c8`, PR #57 fusionnée) ; cluster supprimé ensuite. `controle-observabilite.sh --valeurs k3d --ecartes` : **16 contrôles verts sur 16**.

| Point | Contrôle | Réel | Statut |
|---|---|---|---|
| Bloquante 1 | `helm template` de `supervision.yaml` | Aucun `ClusterRole` Grafana ; `RoleBinding supervision-grafana` vers `Role supervision-grafana-configmaps` (`observabilite`, `configmaps` seules, posé par `infra/k8s/observabilite.yaml`) ; sidecars `RESOURCE=configmap`, `NAMESPACE=observabilite` | OK |
| Bloquante 1 | `MO9-lecture-seule` : `can-i list secrets` (cluster, `observabilite`, `journaux`) pour Grafana, Prometheus, kube-state-metrics, Fluent Bit | `no` partout ; tableaux et source toujours chargés | OK local |
| Bloquante 1 | `MO10-operateur` | Opérateur lancé avec `--namespaces=observabilite` ; son `ClusterRole` (chart non paramétrable) garde les Secrets : écart inscrit dans D09 (MO10) | OK local, écart écrit |
| Bloquante 2 | Requête de `controler_montages` sur k3d | Avant : `ko` (`grafana-admin`, `prometheus-supervision`, `prometheus-supervision-tls-assets-0`, `prometheus-supervision-web-config`) ; après ajout à `secrets-autorises.txt` : `ok` | OK local |
| Mineure 3 | promtool : outbox bloquée, seuil 45 s | `OutboxNonPubliee` active à 1 min 30 (pire cas réel ≈ 1 min 45 < 2 min) | OK |
| Mineure 4 | promtool : OOMKill suivi d'un redémarrage | Active à 5 min, retombée à 15 min (fenêtre de 10 min) | OK |
| Mineure 5 | `US-015-AC3-ecartes` : nombre de messages relevé avant, alerte attendue au-dessus, aucune purge | 0 → 1 message en 38 s ; seul le message de sonde (marqué) retiré, file non purgée si elle contenait déjà des messages | OK local |
| Mineure 6 | `tools/ci/changements.sh` | `infra/observabilite/**` et `infra/k8s/**` déclenchent `outillage` (promtool, masquage, `helm lint infra/observabilite` ajouté au job) | OK |

Empreinte au repos (k3d) : Grafana 13.3.2 `distroless-slim` 368 Mio (limite 512 Mio, aucun redémarrage), Prometheus 3.17.0-rc.0 235 Mio.

Analyse Trivy des images tierces de la supervision (`tools/ci/trivy.sh image`, Trivy 0.76.1 de `tools/ci/outils.yml`, critère de `controler_analyses` : critique ou élevée corrigeable, secrets ; images relevées sur les pods du k3d) :

| Image | Avant | Après | Détail des bloquants restants |
|---|---|---|---|
| Grafana `13.3.2-distroless` → `13.3.2-distroless-slim@sha256:1725b68b…` | 16 | **1** | CVE-2026-137181, `github.com/openfga/openfga` v1.18.3 dans `usr/share/grafana/bin/grafana`, corrigé en 1.23.0. La variante `slim` retire les greffons embarqués (15 constats) ; 13.3.2 est la dernière version publiée, aucune ne corrige openfga |
| Prometheus `v3.16.0-distroless` → `v3.17.0-rc.0-distroless@sha256:1994924c…` | 2 | **0** | Seule version corrigeant `golang.org/x/net` (CVE-2026-78661) : **version candidate**, pas de 3.16.x corrigée |
| k8s-sidecar `2.14.3@sha256:52d311dc…` | 12 | **12** | CVE-2026-107494, CVE-2026-124709 (`libssl3`, `libcrypto3` 3.5.9-r0), CVE-2026-140044 (`busybox`, `busybox-binsh`, `ssl_client` 1.37.0-r31), CVE-2025-47273 (`setuptools` 70.3.0), CVE-2026-114613 et GHSA-6v7p-g79w-8964 (`msgpack` 1.1.2), CVE-2026-97687 et CVE-2026-97689 (`urllib3` 2.7.0) ; 2.14.3 est la dernière version |
| kube-state-metrics `v2.20.0@sha256:42cfe372…` | 11 | **11** | `stdlib` Go 1.26.6 (CVE-2026-111943, CVE-2026-78667, CVE-2026-78669, CVE-2026-97031), `golang.org/x/net` v0.57.0 (CVE-2026-78661, CVE-2026-78669), `golang.org/x/text` v0.40.0 (CVE-2026-56851), `golang.org/x/crypto` v0.54.0 (CVE-2026-56854), `google.golang.org/grpc` v1.79.3 (CVE-2026-84304, CVE-2026-84445, GHSA-hrxh-6v49-42gf) ; v2.20.0 est la dernière version |
| prometheus-operator `v0.95.2@sha256:7986c2af…` | 0 | 0 | |
| prometheus-config-reloader `v0.95.2@sha256:cc74dded…` | 0 | 0 | |

Charts déjà à leur dernière version (`kube-prometheus-stack` 94.5.0, `fluent-bit` 0.59.0). Aucune exception posée dans `.trivyignore` : tant que Grafana, k8s-sidecar, kube-state-metrics et Fluent Bit (rapport US-014) restent bloquants, `controler_analyses` (X20) reste rouge sur AWS et `up.sh` refuse l'ouverture de l'ALB. Décision attendue de Martin (prise le jour même, voir ci-dessous).

### Décisions de Martin (2026-12-07)

Rejoué sur un k3d dédié `k3d-collector-us014` (k3s 1.35.5, 1 serveur, 2 agents, registre local), application par `up-flux.sh --sans-flux --images-locales`, services et front construits depuis `main` `23555c8` (PR #57), Keycloak depuis cette branche ; cluster supprimé ensuite. `controle-observabilite.sh --valeurs k3d --ecartes` : **17 contrôles verts sur 17** (dont `MO9-grafana-sans-droits`, nouveau), rejoué deux fois, et `up-observabilite.sh` rejoué sans erreur (idempotent).

| Décision | Contrôle | Réel | Statut |
|---|---|---|---|
| Sidecar retiré | `helm template` de `supervision.yaml` | Plus d'image k8s-sidecar ; aucun `Role`, `RoleBinding` ni `ClusterRole` Grafana (`rbac.create: false`) ; compte `supervision-grafana` et pod en `automountServiceAccountToken: false` ; source `datasources.yaml` et fournisseur `fournisseurs.yaml` provisionnés par le chart ; ConfigMap `tableaux-collector` (posée par `up-observabilite.sh` avant le chart) montée sur `/var/lib/grafana/dashboards/collector`. `Role supervision-grafana-configmaps` retiré de `infra/k8s/observabilite.yaml`, template `tableaux.yaml` retiré du chart | OK |
| Sidecar retiré | Pod Grafana sur k3d | Un seul conteneur `grafana`, aucun conteneur d'initialisation, aucun volume projeté (aucun jeton), 0 redémarrage | OK local |
| Sidecar retiré | `MO9-grafana-sans-droits` (nouveau dans `controler_droits`) : liaisons `RoleBinding`/`ClusterRoleBinding` vers `observabilite:supervision-grafana`, jeton monté, conteneur autre que `grafana` | Aucune liaison, aucun jeton, aucun sidecar ; `MO9-lecture-seule` toujours vert | OK local |
| Sidecar retiré | `US-015-AC2-tableaux`, `US-015-AC2-source` ; `/api/search`, `/api/datasources` | `collector-canal`, `collector-experience`, `collector-echelle` dans le dossier Collector ; source `prometheus` par défaut, en lecture seule, `http://supervision-prometheus.observabilite:9090` | OK local |
| Sidecar retiré | Requête de `controler_montages` sur k3d | Inchangée : `grafana-admin` (Grafana), trois Secrets de Prometheus ; `secrets-autorises.txt` inchangé | OK local |
| Exceptions Trivy | `verifier-exceptions.sh` | 18 exceptions actives, aucune invalide ni échue (14 ajoutées, échéance 2026-12-23) | OK |
| Prometheus candidate | `v3.17.0-rc.0` conservée, notée dans D09 et le README (« repasser en stable à la sortie de 3.17.0 ») | Écrit | OK |
| — | `US-015-AC3-ecartes` | 0 → 1 message en 43 s, message de sonde retiré | OK local |

Analyse Trivy des 6 images tierces (k8s-sidecar retiré), `tools/ci/trivy.sh image`, même critère que `controler_analyses`, avec `.trivyignore` :

| Image | Bloquants sans `.trivyignore` | Bloquants avec | Identifiants en exception |
|---|---|---|---|
| Fluent Bit `5.2.1@sha256:8db4e4fc…` | 3 | **0** | CVE-2026-107494, CVE-2026-124709, CVE-2026-124851 |
| Grafana `13.3.2-distroless-slim@sha256:1725b68b…` | 1 | **0** | CVE-2026-137181 |
| Prometheus `v3.17.0-rc.0-distroless@sha256:1994924c…` | 0 | **0** | |
| kube-state-metrics `v2.20.0@sha256:42cfe372…` | 11 | **0** | CVE-2026-111943, CVE-2026-78667, CVE-2026-78669, CVE-2026-97031, CVE-2026-78661, CVE-2026-56851, CVE-2026-56854, CVE-2026-84304, CVE-2026-84445, GHSA-hrxh-6v49-42gf |
| prometheus-operator `v0.95.2@sha256:7986c2af…` | 0 | **0** | |
| prometheus-config-reloader `v0.95.2@sha256:cc74dded…` | 0 | **0** | |

`controler_analyses` appelle `tools/ci/trivy.sh`, qui lance Trivy dans `/depot` (racine du dépôt) : Trivy y lit `.trivyignore` par défaut, aucune adaptation nécessaire (preuve : mêmes images avec `--ignorefile /dev/null` → 3, 11 et 1 constats). Limite : un identifiant de `.trivyignore` vaut pour toutes les images (format sans portée par image) ; CVE-2026-78661 et les CVE `golang.org/x/*` seraient aussi ignorées dans une autre image Go.

Empreinte au repos (k3d, `kubectl top`) : Grafana 379 Mio (un seul conteneur, sidecars 2 × 77 Mio supprimés), Prometheus 231 Mio, kube-state-metrics 15 Mio, opérateur 17 Mio.

Autres vérifications : `helm lint infra/observabilite` 0 échec ; shellcheck v0.11.0 (`--severity=warning`) 0 constat sur `controle-observabilite.sh`, `up-observabilite.sh`, `verifier-exceptions.sh` ; `bash tools/tests/*.sh` tous verts ; `trivy.sh config infra infra` 0 bloquant.

### À prouver sur AWS (session 3)

```bash
bash tools/up.sh --fin-lab HH:MM
bash tools/controle-observabilite.sh --contexte collector --valeurs aws --ecartes
bash tools/export-mesures.sh --contexte collector --debut <début du tir, UTC>   # après le tir, avant down.sh
bash tools/controle-apres-deploiement.sh                                       # X17 : aucun port d'observabilité sur l'ALB
```

| AC | Ce qui reste |
|---|---|
| AC1, AC2, AC3, AC5 | Même contrôle sur EKS (places de pods : 6 de plus, à mesurer avec la délégation de préfixes) |
| AC4 | Export après un vrai tir (D13), CSV versionnés dans `docs/mesures/charge/<date>/` |
| AC5 | Inventaire de l'ALB (`controle-apres-deploiement.sh`) : aucune règle ni NodePort vers Grafana ou Prometheus |

### Session AWS 2 du 2026-12-09

Traces : [observabilite-aws-2026-12-09.txt](../../mesures/US-014-015/observabilite-aws-2026-12-09.txt), [alerte-ecartes-aws-2026-12-09.txt](../../mesures/US-014-015/alerte-ecartes-aws-2026-12-09.txt), export [`charge/2026-12-09T1632Z-aws/prometheus/`](../../mesures/charge/2026-12-09T1632Z-aws/prometheus/).

| AC | Résultat sur AWS | Statut |
|---|---|---|
| AC1 | Port 9091 des 4 services et 15692 du broker relevés ; 8 familles de séries | Prouvé |
| AC2 | 3 tableaux versionnés chargés ; Grafana interroge Prometheus | Prouvé |
| AC3 | `--ecartes` : `CanalMessageEcarte` active dans Grafana, 0 → 1 message en 23 s (< 120 s) ; 12 règles chargées. Alerte d'outbox non provoquée sur EKS | Prouvé pour `.ecartes` ; outbox sur k3d seulement |
| AC4 | `export-mesures.sh` après le tir : 12 CSV | Prouvé |
| AC5 | `ClusterIP`, aucun Ingress ; `admin/prom-operator`, anonyme, inscription refusés (401) ; règles de l'ALB = liste blanche, NodePorts de la seule liste Terraform | Prouvé |
| MO9, MO10, MO1 | Lecture seule, Grafana sans droits, opérateur limité, IMDS fermée à Prometheus et Grafana | Verts |

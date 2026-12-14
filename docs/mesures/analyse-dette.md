# Analyse de la dette technique (J6)

Date : 2026-12-11, registre complété le 2026-12-14 à la clôture (DT-07, DT-13, DT-16, DT-20 ; nouvelles DT-21 à DT-23) · Périmètre : sprints 1 à 3 · Fonction : Lead Developer, à valider par Martin.

Méthode : [qualite-indicateurs.md](../processus/qualite-indicateurs.md) § 5. Sources : relevés [sprint 1](indicateurs-sprint-1.md), [sprint 2](indicateurs-sprint-2.md), [sprint 3](indicateurs-sprint-3.md) (et son [JSON](indicateurs-sprint-3.json)), tables « Dette technique » des fichiers de sprint, [audit d'architecture J6](../audits/audit-architecture-2026-12-09.md), [audit de sécurité J6](../audits/audit-securite-2026-12-09.md), rapports de test et API GitHub. Aucun chiffre n'est estimé : une valeur absente est marquée « non mesuré ». Le coût est qualitatif (faible : moins d'une demi-journée, sans risque ; moyen : une journée ou un changement de CI ; élevé : refonte de code ou de tests), sauf quand un audit donne une estimation, citée telle quelle.

Ce document vise le critère C6 : la mesure désigne des axes de réduction de la dette.

## 1. Série par indicateur

| # | Indicateur | Sprint 1 | Sprint 2 | Sprint 3 | Tendance d'ensemble |
|---|---|---|---|---|---|
| I1 | AC couverts par un test vert | Non mesuré | Non mesuré | Non mesuré | Non calculable ; les AC sans preuve étaient des AC d'environnement AWS, tous prouvés au 2026-12-14 |
| I2 | p95 catalogue ; délai de mise à l'échelle | Sans objet | Non mesuré | 7,42 ms ; 21 s (tir depuis le cluster) ; 101,3 ms depuis le poste à travers l'ALB (session AWS 3) | Référence au sprint 3 |
| I3 | 5xx sous perte de pod ; perdus ; écartés | Sans objet | Non mesuré | 0 % ; non mesuré ; 0 | Référence au sprint 3 |
| I4 | Couverture (minimum par module) | Valeurs du poste | Valeurs du poste | `libs/platform` 59,2 % sur `main` ; services de 62,9 % à 86,1 % ; front 87,25 % | Première mesure sur `main` au sprint 3 ; Place de marché 77,3 % → 83,9 % → 86,1 % (deux premières valeurs sur le poste) |
| I5 | Fonctions > 15 ; duplication | Porte `gocognit` seule | Porte `gocognit` seule | 0 nouvelle fonction Go > 15 ; reste non mesuré | Stable, partiel |
| I6 | Bloquants ; exceptions | 0 exception, ouvertes non relevées | 0 exception, ouvertes non relevées | 0 bloquant, 0 Dependabot ouverte, 29 exceptions (0 échue) | Vulnérabilités maîtrisées ; exceptions en hausse (0 → 29, puis 37 lignes au 2026-12-11 après #97, #101, #106) |
| I7 | Réussite `main` ; durée médiane | Non mesuré (84,6 % et 3,3 min sur les sprints 1-2 réunis, recalcul a posteriori) | idem | 45,7 % (63,6 % hors annulations) ; 11,9 min | Défavorable |

## 2. Axes d'amélioration

Éléments revenus plusieurs sprints parmi les pires, ou désignés par la mesure du sprint 3 :

| Axe | Indicateur | Constat répété | Où agir |
|---|---|---|---|
| Durée et stabilité de la CI | I7 | Durée médiane sur `main` multipliée par 3,6 (3,3 → 11,9 min) ; job Go de la Place de marché à 10 min sur le run de référence ; 3 dépassements du délai de 10 min le 2026-12-07 ; tests d'intégration en échec sans lien avec le changement | DT-06, DT-07 |
| AC prouvés seulement sur AWS | I1 | US-008 (AC3, AC6 à AC9) aux sprints 1, 2 et 3 ; US-022 AC6 aux sprints 2 et 3 ; US-010 AC3 aux sprints 1 et 3 | Session AWS 3 ([session-aws-3.md](../processus/session-aws-3.md)) et session AWS 4 : **levé** le 2026-12-14 |
| Couverture du canal | I4 | `libs/platform/broker` et `outbox` cités aux sprints 1 et 3 ; `services/controle/internal/canal` aux sprints 2 et 3 (61,4 % → 62,2 %) | Tests propres du module, ou comptage croisé des bancs (DT-02) |
| Transactions prouvé ailleurs | I4 | DT-05 au sprint 3 : quatre paquets à 0 % | DT-05, DT-06 |
| Exceptions de sécurité | I6 | 0 → 29 identifiants en un sprint, échéance commune du 2026-12-20 au 2026-12-23 | DT-17 |
| Outillage des indicateurs | I1, I5, toutes | Relevés manuels trois sprints de suite | DT-01, DT-03 |

## 3. Dette tracée et capacité consacrée

| ID | Née de | Statut | Remboursement |
|---|---|---|---|
| DT-01 | Relevé du sprint 1 | Ouverte, réduite | Relevé du sprint 3 tiré des artefacts et de l'API, JSON écrit ; programme toujours absent |
| DT-02 | Revue d'US-030, I4 | Ouverte | — |
| DT-03 | Relevé du sprint 2, I5 | Ouverte | — |
| DT-04 | Rapports de test d'US-030, US-031 | **Remboursée** le 2026-11-25 | [PR #55](https://github.com/QVL-Collector/collector/pull/55), [rapport](../rapports/tests/tests-instables-rapport.md) |
| DT-05 | Revue d'US-030, test d'US-032 | Ouverte | — |
| DT-06 à DT-20 | Audits J6, relevé du sprint 3 | Voir § 5 | — |
| DT-21 à DT-23 | Sessions AWS 3 et 4, preuves US-007 et US-016 (2026-12-11 au 2026-12-14) | Voir § 5 | — |

Constats d'audit J6 déjà remboursés (hors `DT-nn`) :

| Constat | Remboursé par | Date |
|---|---|---|
| SEC-J6-01 : exceptions Trivy globales à toutes les images | [PR #81](https://github.com/QVL-Collector/collector/pull/81) | 2026-12-09 |
| SEC-J6-03 et SEC-J6-04 : realm sans politique de mot de passe, session de 10 h, URI locales | [PR #84](https://github.com/QVL-Collector/collector/pull/84) | 2026-12-09 |
| SEC-J6-05 : bases du front non épinglées | [PR #85](https://github.com/QVL-Collector/collector/pull/85) | 2026-12-09 |
| `main` rouge sur govulncheck : vulnérabilités atteignables de `net/http` (toolchain go1.26.11, cinq modules), du 2026-12-11 13:16Z au run vert [48802157751](https://github.com/QVL-Collector/collector/actions/runs/48802157751) | [PR #104](https://github.com/QVL-Collector/collector/pull/104), toolchain go1.26.12 | 2026-12-11 |
| SARIF de govulncheck rejeté par GitHub (`stacks contains duplicate item`) | [PR #104](https://github.com/QVL-Collector/collector/pull/104), piles dédoublonnées dans `tools/ci/govulncheck.sh` | 2026-12-11 |
| DT-10 : preuve US-020 AC8 sur AWS (SEC-J6-06) | Session AWS 3 : [journaux-presignees-2026-12-11.txt](US-020/journaux-presignees-2026-12-11.txt) | 2026-12-11 |
| US-005, session AWS 3 (dette J7) : `down.sh` lancé après G1 écrivait toute la durée écoulée depuis l'allumage (4063 min ≈ 25,73 $, corrigée à la main) et laissait le groupe de sécurité `eks-cluster-sg-collector-*`, qui bloquait le destroy du VPC | [PR #113](https://github.com/QVL-Collector/collector/pull/113) : durée bornée à T-10 de la fin du lab, ligne datée de la session, groupe supprimé quand le cluster est absent | 2026-12-14 |
| Exception Grafana (openfga) | [PR #92](https://github.com/QVL-Collector/collector/pull/92), Grafana 13.4.0 | 2026-12-09 |
| Architecture I2, I3, m1, m2, m5 : statuts, capacité, traces, sous-module de réservation, liens ; règle 2 réécrite (I1, partie documentaire) ; écart MO6 déclaré | [PR #80](https://github.com/QVL-Collector/collector/pull/80), architecture v1.1 | 2026-12-09 |
| 37 alertes Dependabot (3 le 2026-12-07, 34 le 2026-12-09) | [PR #61](https://github.com/QVL-Collector/collector/pull/61), [#82](https://github.com/QVL-Collector/collector/pull/82), [#87](https://github.com/QVL-Collector/collector/pull/87) | 0 alerte ouverte depuis le 2026-12-09 |

**Part de capacité consacrée au remboursement** (cible 20 %) : l'effort n'est pas mesuré. Indicateur de substitution, en nombre de PR fusionnées au sprint 3 : 14 PR de correction de dette, de sécurité ou de CI sur 46, soit 30 % (#41, #55, #61, #70, #72, #81, #82, #84, #85, #86, #87, #89, #91, #92). Les correctifs de déploiement de la session AWS 2 (#71, #74) ne sont pas comptés.

## 4. Effet mesuré

| Dette remboursée | Indicateur | Avant | Après |
|---|---|---|---|
| DT-04 (tests instables) | I7 : échecs Playwright sur `main` (push et quotidien) | 7 du 2026-11-16 au 2026-11-23 | 0 du 2026-11-25 au 2026-12-10 |
| Dépendances vulnérables (#61, #82, #87) | I6 : alertes Dependabot ouvertes | 37 corrigées le 2026-12-07 et le 2026-12-09 | 0 ouverte |
| Trivy fs du verrou npm (#61) | I7 : runs quotidiens en échec sur cette étape | 5 du 2026-12-01 au 2026-12-06, plus 2 `push` le 2026-12-07 | 0 après la fusion de #61 |
| Délai des tests Go (#70) | I7 : dépassements du délai de 10 min | 3 le 2026-12-07 (2 PR, 1 `main`) | 0 ; mais durée médiane sur `main` 11,9 min : la cause (DT-06) reste |
| Grafana 13.4.0 (#92) | I6 : exceptions | 1 bloc (openfga) | Retiré |

## 5. Registre consolidé et décisions

Priorité : **P1** sécurité ou fiabilité, ou échéance avant le 2026-12-23 ; **P2** fiabilité de la CI ou écart déclaré ; **P3** maintenabilité. Décision : **rembourser** (date), **accepter** (risque assumé et motif), **après soutenance** (planifié, non engagé avant J7).

| ID | Dette | Source | Impact | Coût | Priorité | Décision |
|---|---|---|---|---|---|---|
| DT-17 | 37 lignes dans `.trivyignore` au 2026-12-11 (34 après #97, puis #101 et #106), échéances le 2026-12-20 (AWS-0053, AWS-0040) et le 2026-12-23 (toutes les autres). Exceptions ajoutées en session AWS 3, limitées à leur image : prometheus-operator v0.95.2 (CVE-2026-116591, klauspost/compress), k6 (CVE-2026-107891, musl, après la montée en 2.4.0), kube-state-metrics v2.20.0 (GHSA-hrxh-6v49-42gf, grpc) | I6 ; audit sécurité § 4 ; [PR #97](https://github.com/QVL-Collector/collector/pull/97), [#101](https://github.com/QVL-Collector/collector/pull/101), [#106](https://github.com/QVL-Collector/collector/pull/106) | Porte I6 rouge à l'échéance : plus aucune fusion | Faible par bloc (revue, renouvellement ou montée de version) | P1 | **Rembourser** avant le 2026-12-20 : monter les images reconstruites, renouveler les autres avec revue Sécurité datée |
| DT-10 | Preuve US-020 AC8 : CSP des photos après #74 et URL présignées absentes de CloudWatch (SEC-J6-06) | Audit d'architecture § 4 ; audit sécurité | AC de sécurité non prouvé sur l'environnement réel ; le code est corrigé | Faible : étapes 3 et 8 de la session 3 | P1 | **Remboursée** le 2026-12-11 (session AWS 3 : `img-src` limité au bucket, 0 URL présignée dans `/collector/app` et `/collector/audit`) |
| DT-15 | SEC-J6-02 : `verifier-exceptions.sh` ne vérifie que la présence du champ `validation`, pas une validation Sécurité datée | Audit sécurité | Une exception peut entrer sans revue | Faible (format du champ et test du script) | P2 | **Après soutenance**, avant le renouvellement de DT-17 |
| DT-06 | Banc d'intégration de tout le système dans `services/place-de-marche/cmd/place-de-marche` (43 fichiers, 14 458 lignes de tests, binaires des trois autres services compilés), d'où `-timeout 25m` | Audit d'architecture § 4 ; I7 | Job Go de 10 min, durée médiane de 11,9 min sur `main`, Place de marché relancée à chaque changement d'un autre service, DT-05 | Élevé (déplacer 14 000 lignes vers `tests/integration`, nouveau job) | P2 | **Après soutenance** (l'audit juge le déplacement à J-2 inutilement risqué) |
| DT-07 | Tests d'intégration Go instables sous charge : `TestUS021BoutEnBoutRevalidationSurPostgreSQLEtRabbitMQ` et `TestUS031GarantiesDeLaReservation` en échec sur le run 48371053368 (branche de #84, qui ne modifie aucun des deux tests) ; démarrages PostgreSQL en échec dans le [rapport US-014](../rapports/tests/US-014-rapport-tests.md). Le 2026-12-11 : `TestUS021BoutEnBoutRevalidationSurPostgreSQLEtRabbitMQ` en échec sur le run `main` [48792828540](https://github.com/QVL-Collector/collector/actions/runs/48792828540) (AC2, 500 « Erreur interne » au lieu de 201) ; `TestUS031GarantiesDeLaReservation` en échec sur la première tentative du run [48797014875](https://github.com/QVL-Collector/collector/actions/runs/48797014875) (PR #104) : création d'un acheteur de test refusée par Keycloak (`invalidPasswordBlacklistedMessage`), faux positif de la liste noire de mots de passe malgré `infra/identite/keycloak.conf` (probabilité de faux positif ramenée à 1e-9), seconde tentative verte ; suite au 2026-12-14 : DT-23 | I7 ; journaux de CI | `ci-ok` rouge sans cause, relances | Moyen (attentes et marges des tests, comme pour DT-04) | P2 | **Accepter** jusqu'à la soutenance (relance du run) ; **après soutenance** avec DT-06 |
| DT-08 | Événements Keycloak (MO6) : connexions et actions d'administration absentes du groupe d'audit | D09 ; [rapport US-014](../rapports/tests/US-014-rapport-tests.md) ; audit d'architecture | Traçabilité ES-23, ES-10 incomplète | Moyen (realm et Fluent Bit) | P2 | **Accepter** pour le POC : écart déclaré dans l'architecture § 9.8 (#80) ; à faire en V1 |
| DT-14 | Mauvaises configurations du chart rendu et des manifestes : KSV-0011 (27 faibles), KSV-0125 (18 moyennes), KSV-0020 (7 faibles), KSV-0021 (5 faibles), sur les valeurs AWS et k3d du chart, `infra/canal/templates/statefulset.yaml` et `infra/k8s/base-locale.yaml` | I6 (analyse de code, depuis #91) | Non bloquant ; durcissement incomplet | Faible à moyen par règle | P3 | **Accepter** (sous le seuil bloquant) ; **après soutenance** : traiter ou documenter chaque règle |
| DT-18 | Image Keycloak 26.8.2 : 3 vulnérabilités élevées sans version corrigée publiée | I6 (analyse de code `trivy-image-infra-identite`) | Sous le seuil bloquant « élevée corrigeable » ; console non routée par l'ALB | Faible (montée de version à la sortie d'un correctif) | P2 | **Accepter** ; suivre l'analyse quotidienne |
| DT-13 | Dependabot : 15 PR ouvertes au 2026-12-14 (API GitHub) : #3, #11 à #13, #17, #18, #29, #31, #39, #40, #42, [#94](https://github.com/QVL-Collector/collector/pull/94) (actions), #105 et #115 (`klauspost/compress`), [#109](https://github.com/QVL-Collector/collector/pull/109) (node 24 → 26 pour la construction du front, remplace #93, fermée). **3 alertes Dependabot élevées ouvertes depuis le 2026-12-11** (n° 68 à 70, `github.com/klauspost/compress` dans `infra/identite`, `services/interactions` et `services/place-de-marche`) : #105 et #115 couvrent les deux premiers modules, aucune PR ouverte pour la Place de marché | API GitHub (2026-12-14) | Montée de version majeure non testée ; file de PR qui masque les nouvelles ; I6 : « 0 alerte ouverte » du relevé du sprint 3 n'est plus vrai ; aucun impact sur la soutenance | Faible (tri et montée de `compress`), moyen pour node 26 (construction et tests du front) | P2 | **Laissées à l'arbitrage de Martin** ; ne pas fusionner #109 avant la démonstration |
| DT-02 | Porte de couverture « pas de baisse » absente, pas de `couverture-reference.json` | Revue d'US-030 ; I4 | Une baisse passe sans alerte | Moyen (référence tirée du relevé du sprint 3, étape de CI bloquante) | P2 | **Après soutenance** |
| DT-05 | Transactions sans tests propres : `cmd`, `commandes/stockage`, `config`, `migrations` à 0 % | Revue d'US-030 ; I4 | I4 sous-estimé, régression invisible au module | Moyen | P2 | **Après soutenance**, avec DT-06 |
| DT-01 | `tools/indicateurs` absent | Relevé du sprint 1 | Relevés manuels, tendance calculée à la main | Moyen | P3 | **Après soutenance** ; les commandes du relevé du sprint 3 en sont la spécification |
| DT-03 | Duplication (`jscpd`) et complexité du front (`sonarjs`) non outillées | Relevé du sprint 2 ; I5 | I5 partiel | Moyen | P3 | **Après soutenance** |
| DT-09 | Compteur `canal_messages_ecartes_total` non initialisé : le premier écart d'une série ne déclenche pas l'alerte `CanalMiseALEcartParConsommateur` (US-015) | Audit d'architecture § 4 ; revue US-014-015 | Observabilité ; l'écart reste journalisé et visible dans Grafana | Faible (ajouter 0 par motif au démarrage) | P3 | **Après soutenance** |
| DT-11 | `statusRecorder` en double (`libs/platform/logging/middleware.go`, `libs/platform/metrics/middleware.go`) | Audit d'architecture § 4 | Duplication, aucun effet fonctionnel | Faible | P3 | **Après soutenance** |
| DT-12 | Prometheus en version candidate (`v3.17.0-rc.0`) | Audit d'architecture § 4 ; D09 | Version non stable ; choix tracé (seule version corrigée) | Faible | P3 | **Accepter** ; repasser en stable par empreinte à la sortie de la 3.17.0 |
| DT-16 | SEC-J6-07 : `masquer_ip` (`tools/lib.sh`), utilisé par le contrôle après déploiement, remplace toute suite de 12 chiffres, y compris dans une empreinte `sha256`. Constat du 2026-12-14 : `masquer`, donc `journal()` de tous les scripts, a le même défaut (`<compte>` au milieu des empreintes affichées) | Audit sécurité ; constat du 2026-12-14 | Preuve illisible, pas de fuite | Faible (`\b` comme dans `masquer_preuve`) | P3 | **Après soutenance** |
| DT-19 | Frontières de modules non vérifiées en CI (audit d'architecture I1) ; la documentation dit désormais « vérifiées par revue » (#80) | Audit d'architecture | Aucun garde-fou ; état propre au 2026-12-09 | Faible (« script de 15 lignes », audit) | P3 | **Après soutenance** |
| DT-20 | Faux back-end de démonstration embarqué dans le front de production (six clients `demo*`, 1 291 lignes), piloté par `catalogue.source` (audit m3) ; `tools/README.md` garde une ligne `demo.sh` en double au tableau cassé (audit m4) | Audit d'architecture | Deux implémentations à maintenir ; documentation | Moyen (m3) ; faible (m4) | P3 | **Après soutenance** (m3) ; m4 **remboursé** le 2026-12-14 (lignes `up-flux.sh` et `demo.sh` dédoublonnées) |
| DT-21 | Fin de tir de `tools/demo.sh` : la recherche d'adresses IP dans les rapports HTML lit le HTML brut sans décoder le bloc de données compressé de k6, alors que `tools/relire-rapports.sh` le décode | Relecture MT7 d'US-016 AC7 (2026-12-14) | Alerte MT7 de fin de tir incomplète ; compensée par `relire-rapports.sh`, joué sur les 82 fichiers le 2026-12-14 (0 constat) ; aucun impact sur la soutenance | Faible (appeler `relire-rapports.sh` à la place du `grep`) | P3 | **Après soutenance** |
| DT-22 | `demo.sh --profil k3d` : port local 18083 (`PORT_VAGUE`) en dur, conflit possible avec un autre redirecteur ; l'amorçage du catalogue exige une photo, impossible sur k3d sans S3 local (`valeurs-k3d.yaml` sans `adresseS3` ni identifiants, et le chart n'injecte aucun identifiant pour un S3 compatible) | Preuve US-007 AC6 sur k3d (2026-12-14, [#119](https://github.com/QVL-Collector/collector/pull/119)) | Répétition complète de la démonstration impossible sur k3d (catalogue à garnir autrement) ; aucun impact sur la soutenance, jouée sur AWS | Moyen (port paramétrable ; S3 local et identifiants dans le chart) | P3 | **Après soutenance** |
| DT-23 | Test Go instable : Keycloak refuse par intermittence un mot de passe aléatoire (`invalidPasswordBlacklistedMessage`, création d'un acheteur de test, voir DT-07) bien que `infra/identite/keycloak.conf` (faux positifs à 1e-9) soit lu par Keycloak 26.8.2-5, vérifié par `show-config` le 2026-12-14 ; **cause non trouvée** | Journaux de CI ; vérification du 2026-12-14 | `ci-ok` rouge sans cause, relance nécessaire ; aucun impact sur la soutenance | Moyen (cause à établir) | P2 | **Accepter** jusqu'à la soutenance (relance) ; **après soutenance** avec DT-07 |

## 6. Actions retenues

1. **Avant la fin de la session AWS 3** : DT-10 (preuve US-020 AC8), **fait le 2026-12-11**. Les mesures du jour complètent I2 et I3 dans le [relevé du sprint 3](indicateurs-sprint-3.md), section « Session AWS 3 ».
2. **Avant le 2026-12-20** : DT-17 (échéance des exceptions), précédé de DT-15 pour que les renouvellements portent une validation contrôlée.
3. **Après la soutenance, par ordre** : DT-06 puis DT-07, DT-23 et DT-05 (durée et stabilité de la CI, premier axe désigné par I7) ; DT-02 (porte de couverture, référence = relevé du sprint 3) ; DT-01 et DT-03 (outillage des indicateurs) ; puis la maintenabilité (DT-09, DT-11, DT-16, DT-19, DT-20, DT-21, DT-22).
4. **Acceptées pour le POC** : DT-08 (écart déclaré), DT-12, DT-14, DT-18, avec leur condition de sortie.
5. **Arbitrage de Martin** : PR Dependabot ouvertes (DT-13).

État à la clôture du 2026-12-14 : aucune dette ouverte n'empêche la soutenance ; DT-17 reste la seule à échéance (2026-12-20 et 2026-12-23).

Ces actions alimentent la section « Dette technique » de [sprint-3.md](../../backlog/sprints/sprint-3.md) ; elles ne sont pas encore inscrites au backlog comme US.

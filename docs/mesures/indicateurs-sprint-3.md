# Indicateurs du sprint 3

Run de référence : [run 48380497112](https://github.com/QVL-Collector/collector/actions/runs/48380497112) (`push` sur `main`, commit `7847fbd`, PR #84, vert, dernier run de `main` du sprint) · Tir : [2026-12-09T1632Z-aws](charge/2026-12-09T1632Z-aws/evenements.md) (session AWS 2, source cluster) · Date : 2026-12-11

Définitions, seuils et règle de publication : [qualite-indicateurs.md](../processus/qualite-indicateurs.md), [D12](../decisions/D12-indicateurs-qualite.md). Sprint : [sprint-3.md](../../backlog/sprints/sprint-3.md). Sprint précédent : [indicateurs-sprint-2.md](indicateurs-sprint-2.md). Série consolidée et dette : [analyse-dette.md](analyse-dette.md).

**Limite du relevé** : `tools/indicateurs` n'existe toujours pas (DT-01). Contrairement aux sprints 1 et 2, ce relevé lit les sources prévues par D12 : artefacts du run de référence (`i6`, `couverture-*`), API GitHub (PR, runs, alertes) et export du tir. Les commandes sont listées en fin de fichier ; le JSON est [indicateurs-sprint-3.json](indicateurs-sprint-3.json). Fenêtre du sprint : fusions du 2026-11-13 au 2026-12-10 inclus. I7 est aussi recalculé, par la même méthode, sur les sprints 1 et 2 réunis (fusions du 2026-10-26 au 2026-11-12) : c'est la colonne « Sprint N-1 » quand le sprint 2 n'a pas de valeur.

| # | Indicateur | Valeur | Cible | Sprint N-1 | Tendance | État |
|---|---|---|---|---|---|---|
| I1 | AC couverts (dont sécurité) | Non mesuré : JUnit de `main` non croisé avec les AC. AC sans preuve nommés ci-dessous | 100 % | Non mesuré | Non calculable | Non mesuré |
| I2 | p95 catalogue ; délai de mise à l'échelle | p95 consultation 7,42 ms (k6, 89 808 requêtes, 203 req/s en moyenne, 0 erreur) ; nouveau pod prêt 21 s après CPU ≥ cible du HPA ; nœud supplémentaire prêt en 59 s | < 500 ms ; ≤ 90 s | Non mesuré | Référence (premier tir) | OK, tir depuis le cluster ; tir depuis le poste le 2026-12-11 : p95 101,3 ms, 0 % d'erreurs (section « Session AWS 3 ») |
| I3 | 5xx sous perte de pod ; perdus ; écartés | 0 % d'erreurs sur la fenêtre (k6 : 89 808 consultations et 7 186 soumissions) ; pod remplacé en 9 s ; perdus : non mesuré (requête SQL non jouée) ; écartés : 0 sur les 3 files `.ecartes` | < 1 % ; 0 ; 0 | Non mesuré | Référence | OK (perdus : non mesuré) |
| I4 | Couverture par service (min.) | Mesurée sur `main` pour la première fois. Minimum : `libs/platform` 59,2 % ; services : Transactions 62,9 %, Contrôle 69,5 %, Interactions 74,6 %, Place de marché 86,1 % ; front 87,25 % des lignes | Pas de baisse > 0,5 pt | Valeurs du poste seulement | Non calculable (pas de référence sur `main`) | Mesuré, porte absente (DT-02) |
| I5 | Fonctions > 15 ; duplication | 0 nouvelle fonction Go > 15 (porte `gocognit` verte sur les 6 modules du run de référence) ; comptage global, complexité front et duplication non mesurés | 0 nouvelle ; < 3 % | Non mesuré | Non calculable | Partiel (DT-03) |
| I6 | Ouvertes par sévérité ; exceptions ; hors délai | 0 bloquant ; 0 Go atteignable ; 0 secret ; 0 constat Semgrep ; 0 alerte Dependabot ouverte ; 29 exceptions actives, 0 échue, âge max 19 j | 0 ; 0 échue ; 0 | 0 exception | Exceptions en hausse (0 → 29) | OK, alerte sur l'échéance commune |
| I7 | Réussite ; délai de livraison ; durée ; relances | `main` : 21 verts sur 46 runs terminés (45,7 %), 21 sur 33 hors annulations (63,6 %) ; ouverture de PR → run `main` vert : médiane 0,43 h ; durée médiane sur `main` 11,9 min (max 23,1) ; 4 relances (3 sur PR, 1 sur `main`) | ≥ 90 % ; < 1 j ; < 15 min | Sprints 1-2 : 84,6 % (88,0 % hors annulations) ; 0,56 h ; 3,3 min ; 0 relance | Défavorable (réussite, durée, relances), stable (délai) | Alerte (réussite < 80 %) |

Vélocité (hors D12) : 17 points livrés sur le contenu propre (US-028 à US-032, au 2026-11-20 ; US-030 sans son AC7 sur AWS) ; US-033 (2 points) en cours ; aucun des 41 points reportés n'est terminé, mais leurs AC AWS ont avancé en session 2 ([sprint-3.md](../../backlog/sprints/sprint-3.md)). À la clôture du 2026-12-14 : 60 points sur 60 et 33 US sur 33 livrées (section « Session AWS 4 et clôture »).

### Détail I2 et I3 (tir de la session AWS 2)

Source : [evenements.md](charge/2026-12-09T1632Z-aws/evenements.md), `catalogue-resume.json`, `vague-resume.json`, `prometheus/*.csv` du même dossier, et [autoscaler](charge/2026-12-09T1646Z-aws-autoscaler/evenements.md).

| Mesure | Valeur | Attendu |
|---|---|---|
| Consultation (k6) : requêtes ; débit moyen ; p95 ; p90 ; médiane ; erreurs | 89 808 ; 203,1 req/s ; 7,42 ms ; 5,40 ms ; 2,98 ms ; 0 % | p95 < 500 ms ; < 1 % |
| Vague de soumissions (k6) : requêtes ; p95 ; erreurs | 7 186 ; 104,96 ms ; 0 % | < 1 % |
| HPA de la Place de marché : nouveau pod prêt ; réplicas au plus ; retour au repos | 21 s ; 6 ; 61 s | ≤ 90 s ; ≤ 6 ; ≤ 10 min |
| KEDA du Contrôle : 2 consommateurs prêts après le seuil | 0 s | ≤ 60 s |
| KEDA d'Interactions | Seuil non franchi, 1 consommateur | US-033 AC2 : franchi le 2026-12-11, avec réserve (section « Session AWS 3 ») |
| Cluster Autoscaler : nœud supplémentaire prêt ; retour à 3 nœuds | 59 s ; 251 s | ≤ 300 s |
| Perte d'un pod de la Place de marché au pic | Retour à 5 pods prêts en 9 s | ≤ 60 s |
| 5xx (Prometheus, `taux_erreurs_5xx.csv`) | Aucune série retournée sur la fenêtre | < 1 % |
| Files `.ecartes` (`controle.demandes`, `pdm.resultats-controle`, `interactions.publication-decidee`) | 0 sur toute la fenêtre | 0 |
| Événements perdus (outbox publiées − traitées, SQL) | Non mesuré | 0 |

**Limite** : le tir part d'un Job dans le cluster (`--source cluster`), pas du poste comme le prévoit D13 ; il ne traverse donc pas l'ALB. Le tir depuis le poste (US-016 AC1) et la comparaison d'étalonnage (US-033 AC1) ont été faits en session AWS 3 (section « Session AWS 3 »).

### Détail I4 (run de référence)

Calcul : artefacts `couverture-<module>` (`go test -covermode=atomic -coverpkg=./...`), `go tool cover -func` relancé sur chaque profil (mêmes totaux que le calcul par instruction) ; `couverture-web/coverage-summary.json` (Vitest, v8).

| Module | Couverture | Paquet le plus faible |
|---|---|---|
| `services/place-de-marche` | 86,1 % | `internal/comptes` 0 % (5 instructions), `internal/comptes/stockage` 47,1 %, `cmd/place-de-marche` 64,8 % |
| `services/interactions` | 74,6 % | `cmd/interactions` 56,0 % |
| `services/controle` | 69,5 % | `cmd/controle` 0 %, `internal/config` 0 %, `internal/canal` 62,2 % |
| `services/transactions` | 62,9 % | `cmd/transactions`, `internal/commandes/stockage`, `internal/config`, `internal/migrations` : 0 % (DT-05) |
| `libs/platform` | 59,2 % | `broker` 1,0 %, `outbox` 1,3 % : non exercés par les tests du module ; les bancs des services s'en servent mais `-coverpkg=./...` ne compte que le module testé |
| `infra/identite` | Profil vide (aucune instruction comptée) | — |
| `web` | Lignes 87,25 % ; instructions 87,23 % ; fonctions 88,88 % ; branches 76,54 % | — |

Comparaison indicative avec le sprint 2 (valeurs du poste, pas de `main`) : Place de marché 83,9 % → 86,1 % ; `controle/internal/canal` 61,4 % → 62,2 %. Ces valeurs servent de première référence ; la porte « pas de baisse » n'existe pas encore (DT-02).

### Détail I6 (run de référence et API GitHub)

| Source | Compteurs |
|---|---|
| `exceptions-trivy` (artefact `i6`) | 29 actives, 0 échue, 0 renouvelée, âge max 19 jours |
| govulncheck, 6 modules | 0 atteignable ; non atteignables : 1 dans `libs/platform`, Interactions, Place de marché et Transactions, 0 dans Contrôle et `infra/identite` |
| gitleaks (historique complet) | 0 secret |
| Semgrep (règles du projet) | 0 constat, 0 erreur d'outil |
| Trivy config (`infra/`, Dockerfile, manifestes, chart rendu) | 0 vulnérabilité ; mauvaises configurations : 34 moyennes, 185 faibles, 0 bloquante |
| Trivy fs (verrou npm du front) | 0 |
| Alertes Dependabot | 0 ouverte ; 66 corrigées depuis le début du projet, dont 34 le 2026-12-09 et 3 le 2026-12-07 |
| Alertes d'analyse de code ouvertes sur `main` (SARIF) | Image Keycloak (`trivy-image-infra-identite`) : 3 élevées sans version corrigée publiée (sous le seuil bloquant « élevée corrigeable »), 40 moyennes, 21 faibles ; images des quatre services : notes seulement ; `trivy-config` : 34 moyennes, 185 faibles |

Les images des services sont analysées sur les PR, chaque jour et à la publication, pas dans les jobs Go d'un `push` : l'artefact `i6` du run de référence n'a donc pas de compteur Trivy image. Échéances des exceptions : 2 identifiants le 2026-12-20 (AWS-0053, AWS-0040), les autres le 2026-12-23. Après la fin du sprint, la PR #97 (2026-12-11) porte `.trivyignore` à 34 identifiants, tous au 2026-12-23 sauf les deux précédents.

### Détail I7 (API GitHub, workflow CI)

| Mesure | Sprint 3 | Sprints 1-2 (a posteriori) |
|---|---|---|
| PR fusionnées | 46 | 26 |
| Délai création → fusion : médiane ; moyenne ; max | 0,22 h ; 46,2 h ; 341,4 h | 0,34 h ; 8,7 h ; 210,6 h |
| PR fusionnées en moins d'un jour | 37 sur 46 | 25 sur 26 |
| Premier run CI de la PR vert | 33 sur 46 (71,7 %) ; 33 sur 41 hors annulations (80,5 %) | 20 sur 26 (76,9 %) |
| Runs `pull_request` terminés : verts, échecs, annulés | 106 : 67, 26, 13 | 56 : 40, 14, 2 |
| Runs `push` sur `main` terminés : verts, échecs, annulés | 46 : 21, 12, 13 | 26 : 22, 3, 1 |
| Runs quotidiens (`schedule`) : verts sur terminés | 18 sur 27 | 13 sur 17 |
| Durée médiane d'un run (fin − début) : PR ; `main` ; quotidien | 7,8 min ; 11,9 min ; 10,7 min | 2,2 min ; 3,3 min ; 4,2 min |
| Durée max sur `main` | 23,1 min | 7,4 min |
| Relances (`run_attempt` > 1) : PR ; `main` | 3 ; 1 | 0 ; 0 |
| Ouverture de PR → run `main` vert terminé : médiane | 0,43 h (21 PR ; les 25 autres n'ont pas de run `main` vert propre) | 0,56 h (22 PR) |

Annulations sur `main` : 13 runs annulés avant tout job, remplacés dans le groupe de concurrence `ci-refs/heads/main` par un `push` plus récent, tous pendant la rafale de fusions du 2026-12-07 et du 2026-12-09.

Échecs sur `main` (12), par cause :

| Cause | Runs | Corrigé par |
|---|---|---|
| Publication : clé de déploiement `env/demo` absente (`ENV_DEMO_CLE` vide) | 3 (2026-12-07) | Configuration du dépôt, run suivant vert |
| Publication : `unknown blob` à la poussée d'une image | 1 (2026-12-09 18:28) | Run suivant vert (`7847fbd`) |
| Playwright du build de démonstration (DT-04) | 4 (2026-11-16, 2026-11-20) | [PR #55](https://github.com/QVL-Collector/collector/pull/55), 2026-11-25 |
| Trivy fs : verrou npm du front vulnérable | 2 (2026-12-07) | [PR #61](https://github.com/QVL-Collector/collector/pull/61) |
| govulncheck : chaîne Go vulnérable | 1 (2026-11-13) | [PR #41](https://github.com/QVL-Collector/collector/pull/41) |
| Tests Go de la Place de marché : délai de 10 min dépassé | 1 (2026-12-07) | [PR #70](https://github.com/QVL-Collector/collector/pull/70) (délai porté à 25 min) |

Run de référence : 14,5 min de bout en bout ; chemin critique : job Go de la Place de marché, 10,0 min, puis publication, 4,1 min.

## Trois pires éléments par indicateur

| # | Élément 1 | Élément 2 | Élément 3 |
|---|---|---|---|
| I1 | US-008 : AC3, AC6 à AC9 (realm et navigateur sur AWS) | US-022 AC6 (OTP admin sur le site déployé) ; US-030 AC7 (réserver depuis Internet) | US-020 AC8 (CSP et URL présignées dans CloudWatch) ; US-033 AC1, AC2 |
| I2 | `/marche/v1/vendeur/articles/{id}/photos` : p95 Prometheus max sur la fenêtre du tir 48,8 ms | `/marche/v1/vendeur/articles` : 24,2 ms | `/marche/v1/vendeur/articles/{id}/soumission` : 24,1 ms |
| I3 | Événements perdus non mesurés (SQL après tir non jouée) | Interactions : seuil KEDA jamais atteint, reprise sous charge non observée (franchi le 2026-12-11, section « Session AWS 3 ») | — |
| I4 | `libs/platform` : `broker` 1,0 %, `outbox` 1,3 % | `services/transactions` : stockage, configuration, migrations et binaire à 0 % (DT-05) | `services/controle` : `cmd` et `config` à 0 %, `canal` 62,2 % |
| I5 | Non mesuré globalement (DT-03) | | |
| I6 | Image Keycloak : 3 élevées sans correctif publié | Trivy config : 34 moyennes (chart rendu et manifestes) | Exceptions : 29 identifiants à échéance du 2026-12-20 ou du 2026-12-23 |
| I7 | Job Go de la Place de marché : 10 min, banc d'intégration multi-services (DT-06) | Publication : 4 échecs (clé absente, `unknown blob`) | Test instable `TestUS021BoutEnBoutRevalidationSurPostgreSQLEtRabbitMQ` (DT-07) |

## Changements de seuil ou de périmètre

- Délai des tests Go porté de 10 à 25 min, et job de 30 min ([PR #70](https://github.com/QVL-Collector/collector/pull/70), 2026-12-07). Le seuil I7 (< 15 min) n'est pas modifié.
- Trivy config analyse le chart applicatif rendu et refuse un chart sauté ([PR #91](https://github.com/QVL-Collector/collector/pull/91)) : le périmètre de I6 s'élargit, d'où la hausse des mauvaises configurations relevées.
- Exceptions Trivy restreintes aux images visées ([PR #81](https://github.com/QVL-Collector/collector/pull/81), SEC-J6-01).
- I2 et I3 : tir depuis le cluster et non depuis le poste (écart à D13, rattrapé en session AWS 3 le 2026-12-11).

## Analyse

- **Premier relevé mesuré** : I2, I3, I4, I6 et I7 ont une valeur lue à la source ; I1 reste non mesuré et I5 partiel. C6 dispose d'au moins quatre indicateurs mesurés.
- **Performance et fiabilité (I2, I3)** : très en dessous des seuils (p95 7 ms pour 500 ms, 0 % d'erreurs, remplaçant en 9 s). La marge est large, mais le tir ne traverse pas l'ALB : la mesure depuis le poste reste à faire.
- **Livraison (I7)** : c'est l'indicateur en alerte. Le taux de réussite sur `main` chute (84,6 % → 45,7 %, ou 63,6 % hors annulations) et la durée médiane passe de 3,3 à 11,9 min. Ce n'est pas un effet de l'instabilité seule : 4 échecs viennent de la mise en route du job de publication, 3 de dépendances vulnérables détectées par les portes (ce qui est leur rôle), 4 du test Playwright instable corrigé le 2026-11-25. Axe d'amélioration principal : la durée, due au banc d'intégration multi-services de la Place de marché (DT-06), qui rend aussi les tests Go sensibles à la charge (DT-07).
- **Délai de PR** : la médiane reste courte (13 min) ; la moyenne (46 h) est tirée par six PR ouvertes du 2026-11-23 au 2026-11-25 et fusionnées le 2026-12-07 (#52, #53, #56 à #59), restées en attente pendant le blocage AWS ; 9 PR sur 46 ont dépassé un jour.
- **Sécurité (I6)** : 0 alerte Dependabot ouverte depuis le 2026-12-09 et 0 bloquant. Le point d'attention est l'échéance : 29 identifiants expirent le 2026-12-20 ou le 2026-12-23, ce qui fera tomber la porte si rien n'est renouvelé ni soldé.
- **Couverture (I4)** : enfin mesurée sur `main`. Les trous sont ciblés : code d'assemblage (`cmd`, `config`), Transactions prouvé par le banc d'un autre service (DT-05), et `libs/platform` dont le canal et l'outbox ne sont pas comptés.

## Session AWS 3 (2026-12-11)

Mesures de la session `20261211T1309Z`, lues dans leurs archives ([PR #107](https://github.com/QVL-Collector/collector/pull/107)). Tir principal : [2026-12-11T1400Z-aws](charge/2026-12-11T1400Z-aws/evenements.md) (source poste, à travers l'ALB, vague de soumissions et perte d'un pod) ; étalonnage : [2026-12-11T1420Z-aws](charge/2026-12-11T1420Z-aws/evenements.md) (source cluster, sans vague ni perte).

| Mesure | Valeur | Source |
|---|---|---|
| US-016 AC1 : tir depuis le poste à travers l'ALB : requêtes ; débit ; p95 ; p90 ; médiane ; erreurs | 89 707 ; 203,6 req/s ; 101,3 ms ; 98,0 ms ; 91,5 ms ; 0 % (contrôles 100 %, code k6 0, seuils respectés) | `charge/2026-12-11T1400Z-aws/catalogue-resume.json`, [US-016/tir-poste-2026-12-11.txt](US-016/tir-poste-2026-12-11.txt) |
| Vague de soumissions (même tir) : requêtes ; p95 ; erreurs | 7 198 ; 107,9 ms ; 0 % | `charge/2026-12-11T1400Z-aws/vague-resume.json` |
| HPA de la Place de marché : nouveau pod prêt ; réplicas au plus ; retour à 2 | 0 s (au relevé du franchissement) ; 6 ; 103 s | `evenements.md` du tir |
| KEDA du Contrôle : 2 consommateurs prêts après le seuil ; retour à 1 | 20 s (47 s après le début de la vague) ; 56 s après la fin du tir | `evenements.md` du tir |
| US-033 AC2 : KEDA d'Interactions, seuil franchi → 2 consommateurs prêts | 0 s, 67 s après le début de la vague ; montée 1 → 2 au relevé de 14:08:06 de `suivi.csv`, retour à 1 à 14:10:56. **Réserve** : la mesure dédiée (verrou de 90 s sur `notification`) a commencé avec 2 consommateurs déjà prêts ; file montée à 1 180, retour à 1 consommateur 59 s après la levée du verrou ; le délai seuil → prêt n'y est pas isolé | `evenements.md`, `suivi.csv` du tir ; [US-033/interactions-keda-2026-12-11.txt](US-033/interactions-keda-2026-12-11.txt) |
| Perte d'un pod de la Place de marché au pic | Retour à 5 pods prêts en 9 s | `evenements.md` du tir |
| I3 : 5xx ; écartés | Aucune série 5xx retournée sur la fenêtre ; 0 sur les 3 files `.ecartes` à chaque relevé | `prometheus/taux_erreurs_5xx.csv`, `prometheus/files_ecartes.csv` du tir |
| US-033 AC3 : réservations pendant le tir, chevauchements | Réservation 201, second acheteur 409, rejeu 200 (même commande) ; après le tir : 1 commande en base, 0 chevauchement | [US-033/reservation-pendant-tir-2026-12-11.txt](US-033/reservation-pendant-tir-2026-12-11.txt), [US-033/double-reservation-2026-12-11.txt](US-033/double-reservation-2026-12-11.txt) |
| I3 : événements perdus (SQL après tir) | Non mesuré (requête non jouée) | — |
| US-004 AC2 : HTTPS 200 ; AC4 : `down` | 24 min 42 s après le début de `up.sh` ; extinction non relevée à la date de ce relevé (US-005 AC2 en cours) | [US-004/up-2026-12-11.txt](US-004/up-2026-12-11.txt), [sessions.csv](sessions.csv) |

US-033 AC1 : comparaison du tir d'étalonnage avec le tir à quatre services de la session 2 (mêmes seuils, source cluster) ; [US-033/etalonnage-2026-12-11.txt](US-033/etalonnage-2026-12-11.txt).

| Mesure | Tir à quatre services (2026-12-09T1632Z, vague et perte d'un pod) | Étalonnage 2026-12-11T1420Z (sans vague ni perte) | Écart |
|---|---|---|---|
| Requêtes de consultation | 89 808 | 89 791 | −17 |
| Débit moyen | 203,1 req/s | 203,1 req/s | 0 |
| p95 | 7,42 ms | 9,13 ms | +1,71 ms |
| Médiane | 2,98 ms | 2,77 ms | −0,21 ms |
| Taux d'erreur | 0 % | 0 % | 0 |

Lecture : les deux tirs restent à plus de 50 fois sous le seuil de p95 (500 ms), sans erreur. L'étalonnage, sans vague ni perte de pod, n'est pas plus rapide que le tir à quatre services au p95 : la vague et la perte d'un pod n'ont pas dégradé la consultation de façon mesurable. Le tir depuis le poste (p95 101,3 ms, médiane 91,5 ms) ajoute le trajet poste → ALB, absent des tirs depuis le cluster : c'est la mesure de latence vue d'un client.

## Session AWS 4 et clôture (2026-12-14)

Session `20261214T0900Z`, sans tir de charge : I2 et I3 ne changent pas. Preuves : [PR #117](https://github.com/QVL-Collector/collector/pull/117).

| Mesure | Valeur | Source |
|---|---|---|
| Allumage (US-004 AC2, rejoué) : HTTPS 200 | 41 min (cible 45, alerte 60) ; 24 min 42 s le 2026-12-11 | [sessions.csv](sessions.csv) |
| Contrôle après déploiement | Rouge : X20, image Keycloak (CVE-2026-124024, glibc) ; corrigé après la session par [#114](https://github.com/QVL-Collector/collector/pull/114), non rejoué sur AWS | [US-004/controle-20261214T0900Z.txt](US-004/controle-20261214T0900Z.txt) |
| Extinction (X5) | 18 min (cible 20), destroy 0, inventaire 0 ; session 3 : 24 min après G1 | [sessions.csv](sessions.csv) |
| Coût de la session ; cumul | 85 min, ≈ 0,54 $ ; ≈ 3,10 $ sur 50 $ pour 4 sessions (495 min) | [couts.csv](couts.csv) |
| I1 : AC sans preuve | Aucun : US-008 AC8 (CI, [#110](https://github.com/QVL-Collector/collector/pull/110)), US-009 AC5 (CI, [#111](https://github.com/QVL-Collector/collector/pull/111)), US-030 AC7 (EKS), US-005 AC2 (G1 réel, [#112](https://github.com/QVL-Collector/collector/pull/112)) et AC3, US-007 AC1, AC2, AC6 à AC8 ([#116](https://github.com/QVL-Collector/collector/pull/116), [#119](https://github.com/QVL-Collector/collector/pull/119)), US-016 AC7 prouvés du 2026-12-11 au 2026-12-14. I1 reste non mesuré au sens de D12 (JUnit non croisé avec les AC, DT-01) | Fiches US |
| US livrées | 33 sur 33, validées par Martin ; sprint 3 : 60 points sur 60 | [sprint-3.md](../../backlog/sprints/sprint-3.md), bilan de clôture |

## Dettes ouvertes (`DT-nn`)

Registre complet, priorités et décisions : [analyse-dette.md](analyse-dette.md).

| ID | Constat | État au relevé |
|---|---|---|
| DT-01 | `tools/indicateurs` absent | Ouverte, réduite : relevé tiré des sources prévues, commandes listées, JSON écrit à la main |
| DT-02 | Porte de couverture « pas de baisse » absente | Ouverte : I4 mesuré sur `main`, référence disponible dans ce relevé, porte toujours non bloquante |
| DT-03 | Duplication et complexité front non outillées | Ouverte : aucun `jscpd` ni `sonarjs` dans le dépôt |
| DT-04 | Tests Vitest et Playwright instables | Remboursée le 2026-11-25 ([PR #55](https://github.com/QVL-Collector/collector/pull/55)) : aucun échec Playwright ni Vitest sur `main` après cette date (dernier le 2026-11-23) |
| DT-05 | Transactions sans tests propres | Ouverte : couverture de Transactions 62,9 %, quatre paquets à 0 % |
| DT-06 | Banc d'intégration multi-services dans `cmd/place-de-marche`, tests à `-timeout 25m` | Nouvelle (audit d'architecture J6, I7) |
| DT-07 | Tests d'intégration Go instables sous charge | Nouvelle (I7) |
| DT-21 à DT-23 | Contrôle MT7 de fin de tir de `demo.sh`, profil k3d de `demo.sh`, refus intermittent de mot de passe par Keycloak | Ajoutées le 2026-12-14, sans impact sur la soutenance |

## Sources et commandes

Lecture seule, jeton fin de l'organisation lu depuis un fichier local et jamais affiché.

```bash
gh pr list -R QVL-Collector/collector --state all --limit 200 \
  --json number,title,state,createdAt,mergedAt,closedAt,headRefName,mergeCommit
gh api --paginate "repos/QVL-Collector/collector/actions/runs?per_page=100&created=2026-10-20..2026-12-11"
gh api "repos/QVL-Collector/collector/actions/runs/<id>/jobs?per_page=50"        # cause des échecs
gh api "repos/QVL-Collector/collector/actions/jobs/<id>/logs"                     # tests en échec
gh run download 48380497112 -R QVL-Collector/collector -p 'couverture-*' -p 'i6' -p 'i6-config'
go tool cover -func=couverture.out                                                # dans chaque module
gh api --paginate "repos/QVL-Collector/collector/dependabot/alerts?per_page=100"
gh api --paginate "repos/QVL-Collector/collector/code-scanning/alerts?state=open&per_page=100"
```

Durée d'un run : `updated_at − run_started_at` des runs `success` ou `failure`. Délai de livraison : `createdAt` de la PR → `updated_at` du run `push` dont `head_sha` est le commit de fusion, s'il est vert. Premier passage : premier run `pull_request` du workflow CI sur la branche de la PR.

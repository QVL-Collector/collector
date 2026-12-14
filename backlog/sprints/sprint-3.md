# Sprint 3 — Diffusion vers Interactions, réservation par Transactions, rattrapage AWS

Processus et cérémonies : [developpement.md](../../docs/processus/developpement.md). Clôture : [PILOTAGE.md](../../docs/PILOTAGE.md) § 3.4. Backlog : [BACKLOG.md](../BACKLOG.md).

| Champ | Valeur |
|---|---|
| Jalon | J5 bis |
| Dates | 2026-11-13 (premier merge) → 2026-12-10 (J6, fin fixée par Martin le 2026-12-07). Prévues au plan : 2026-11-15 → 2026-11-17 |
| Statut | Terminé le 2026-12-10 ; revue et rétrospective consignées le 2026-12-11 ; preuves de la session AWS 3 reportées le 2026-12-11 dans les US et dans le relevé d'indicateurs |

## Objectif

À la fin du sprint, les quatre services de l'option P2 tournent sur EKS : la décision de publication est diffusée à Interactions et notifiée au vendeur sans perte, un acheteur réserve un article publié par un appel synchrone authentifié, et la charge, la perte d'instance et le troisième profil de mise à l'échelle sont démontrés sur l'environnement managé (C2, C3, C5, C8, avec C6 et C7).

Contenu de [D02](../../docs/decisions/D02-decoupage-applicatif.md), « Découpage indicatif en sprints », ligne S3 : diffusion de « décision de publication » vers Interactions minimal et notification au vendeur ; Transactions réduit à la réservation, appel synchrone authentifié, espace acheteur ; tests de contrat, de concurrence et négatifs de service à service ; Interactions arrêté puis relancé sans perte (ENF-12) ; troisième profil de mise à l'échelle ; tir sur la consultation rejoué en non-régression avec les quatre services.

S'y ajoutent les US des sprints 1 et 2 reportées faute d'AWS ([sprint-1.md](sprint-1.md), [sprint-2.md](sprint-2.md)).

## US engagées

Statuts au 2026-12-09 (après la session AWS 2), mis à jour le 2026-12-11 après la session AWS 3 pour les US qu'elle a touchées.

### Contenu propre au sprint 3

| US | Titre | Fonction(s) | Engagement | Statut | Dépend de | PR |
|---|---|---|---|---|---|---|
| [US-030](../US-030-reserver-article.md) | Réserver un article publié | Back, Front, DevOps | Ferme | Livrée partiellement, AC AWS à prouver (AC7 : refus par politique réseau prouvé sur EKS le 2026-12-09, appel depuis Internet à tracer) | US-006, US-008, US-010 | [#45](https://github.com/QVL-Collector/collector/pull/45) |
| [US-031](../US-031-garanties-reservation.md) | Garantir qu'un objet unique n'est réservé qu'une fois | Back | Ferme | Livrée | US-030 | [#46](https://github.com/QVL-Collector/collector/pull/46) |
| [US-028](../US-028-notification-vendeur.md) | Être notifié de la décision de publication | Back, Front, DevOps | Ferme | Livrée | US-011, US-013, US-025 | [#37](https://github.com/QVL-Collector/collector/pull/37) |
| [US-029](../US-029-reprise-interactions.md) | Aucune notification perdue quand Interactions est arrêté | Back, DevOps | Ferme | Livrée | US-028 | [#38](https://github.com/QVL-Collector/collector/pull/38) |
| [US-032](../US-032-espace-acheteur.md) | Suivre ses réservations dans l'espace acheteur | Back, Front | Coupable | Livrée | US-031 | [#47](https://github.com/QVL-Collector/collector/pull/47) |
| [US-033](../US-033-non-regression-quatre-services.md) | Rejouer la charge avec les quatre services | DevOps, Test | Coupable | Livrée le 2026-12-11 (session AWS 3) : AC1 à AC3 prouvés, réserve sur AC2 (délai seuil → second consommateur non isolé) | US-016, US-028, US-030 | — |

### Reportées des sprints 1 et 2

| US | Titre | Sprint d'origine | Statut | Session AWS | PR |
|---|---|---|---|---|---|
| [US-004](../US-004-environnement-aws-https.md) | Allumer, exposer en HTTPS et éteindre l'environnement AWS | 1 | Livrée le 2026-12-11 : AC2 en 24 min 42 s, AC9 vert après les exceptions #97, #101, #106, AC10 (refus) prouvé | 1, 2, 3 (faites) | [#50](https://github.com/QVL-Collector/collector/pull/50) (partiel) |
| [US-005](../US-005-garde-fous-cout.md) | Garde-fous de coût | 1 | En cours : AC1, AC4, AC5 prouvés, AC7 armé ; restent AC2 (G1 déclenché), AC3 (`--prolonger`) | 2 (faite), suivante | — |
| [US-006](../US-006-cloisonnement-cluster.md) | Cloisonnement du cluster | 1 | En cours : AC1 à AC7 prouvés sur EKS le 2026-12-09 (163 ok, 0 ko) | 2 (faite) | — |
| [US-007](../US-007-livraison-images-signees-flux.md) | Livraison continue : images signées et Flux | 1 | Livrée : AC3, AC4 (refus compris), AC5, AC9 prouvés sur EKS ; AC1, AC2, AC7, AC8 par la CI et GHCR ; AC6 sur k3d avec les empreintes d'`env/demo` (2026-12-14) | 2, 3 (faites) | — |
| [US-008](../US-008-connexion-keycloak.md) | Se connecter par le serveur d'autorisation : AC d'environnement | 1 | Livrée partiellement : AC3, AC6, AC7, AC9 prouvés le 2026-12-11 ; reste AC8 (contrôle du realm en CI) | 3 (faite) | [#15](https://github.com/QVL-Collector/collector/pull/15) |
| [US-009](../US-009-brouillon-article-vendeur.md) | Créer et modifier un brouillon d'article : AC d'environnement | 1 | Livrée côté back ; AC10 prouvé le 2026-12-11 ; reste AC5 (OpenAPI en CI) | 3 (faite) | [#14](https://github.com/QVL-Collector/collector/pull/14) |
| [US-010](../US-010-catalogue-public.md) | Consulter le catalogue public : AC d'environnement | 1 | Livrée le 2026-12-11 : AC3 (double amorçage sans doublon) prouvé | 2, 3 (faites) | [#6](https://github.com/QVL-Collector/collector/pull/6) |
| [US-014](../US-014-journaux-centralises.md) | Journaux centralisés et corrélés (partie DevOps) | 1 | Livrée le 2026-12-11 : AC3 (incident retrouvé dans CloudWatch) et AC4 (audit réel) prouvés | 2, 3 (faites) | — |
| [US-015](../US-015-metriques-tableaux-de-bord.md) | Métriques et tableaux de bord | 2 | En cours : AC1 à AC5 prouvés sur AWS (alerte d'outbox sur k3d seulement) | 2 (faite) | — |
| [US-016](../US-016-montee-en-charge-catalogue.md) | Absorber un pic de visiteurs sur le catalogue | 2 | En cours : AC1 depuis le poste prouvé le 2026-12-11, AC2 à AC6 sur EKS ; reste la relecture d'AC7 à tracer | 2, 3 (faites) | — |
| [US-017](../US-017-perte-instance-sous-charge.md) | Rester disponible quand une instance tombe sous charge | 2 | En cours : AC1, AC3, AC4 prouvés sur EKS (remplaçant en 9 s, 0 % d'erreurs) ; AC2 fait le 2026-12-11 (I3 inscrit au [relevé](../../docs/mesures/indicateurs-sprint-3.md)) | 2 (faite) | — |
| [US-020](../US-020-photo-securisee.md) | Ajouter une photo à un article, en toute sécurité | 2 | Livrée le 2026-12-11 : AC8 complet (CSP limitée au bucket, aucune URL présignée dans CloudWatch) | 2, 3 (faites) | [#59](https://github.com/QVL-Collector/collector/pull/59) |
| [US-026](../US-026-controle-echelle-file.md) | Absorber une vague de soumissions (KEDA sur le Contrôle) | 2 | En cours : AC1 à AC4 prouvés sur EKS, AC5 sur k3d | 2 (faite) | — |

## Plan des sessions AWS

Session de 4 h au plus (Learner Lab), `down.sh` terminé avant « End Lab ». Journal : [sessions.csv](../../docs/mesures/sessions.csv), coûts : [couts.csv](../../docs/mesures/couts.csv).

| Session | Date | Contenu | Résultat |
|---|---|---|---|
| 1 | 2026-11-20 | US-004 : `bootstrap.sh`, premier `up` (HTTPS 200 en 16 min), contrôle après déploiement, `down` (9 min, inventaire vide) | Faite : 58 min, ≈ 0,33 $ ; AC9 rouge (image nginx provisoire) |
| 2 | 2026-12-09 | Prévu : fin d'US-004, US-005, US-006, US-007, AC AWS d'US-008, US-009, US-010, US-030 AC7, US-027 AC4 et AC5, US-022 AC6, Playwright. **Contenu de la session 3 avancé** : US-014, US-015, US-016, US-017, US-020 (AC8), US-026, US-033 | Faite : 125 min, ≈ 0,79 $ (cumul ≈ 1,12 $), `down` en 14 min, inventaire vide. **Fait** : US-004 AC4, AC7, AC8, AC11 ; US-005 AC1, AC4, AC5, AC7 (armé) ; US-006 AC1 à AC7 ; US-007 AC3, AC4, AC9 ; US-010 AC5 ; US-014 AC2, AC5, AC6 ; US-015 AC1 à AC5 ; US-016 AC2 à AC6 (R7 levé) ; US-017 AC1, AC3 ; US-020 AC8 (bucket) ; US-026 AC1 à AC4 ; US-027 AC4, AC5 ; US-033 AC3. Contrôle après déploiement rouge (X20 `analyse-image`, 4 images tierces). Correctifs : PR #71, #72, #74 |
| 3 | 2026-12-11 | Prévu : US-004 AC2 (mesure propre) et AC9 (après décision sur CVE-2026-136270 et CVE-2026-140044) ; US-005 AC2 (G1 déclenché sans `down`) et AC3 (`--prolonger`) ; US-007 AC5 (retour arrière) ; US-008 AC3, AC6 (comptes de démonstration, rejeu du jeton de rafraîchissement) et AC7 à AC9 ; US-009 AC10 (refus de la base) ; US-010 AC3 (amorçage idempotent) ; US-014 AC3, AC4 ; US-016 AC1 depuis le poste ; US-020 AC8 (CSP après #74, URL présignées dans les journaux) ; US-022 AC6 (OTP admin dans le navigateur, Martin) ; US-030 AC7 (appel de « réserver » depuis Internet à tracer ; refus par la politique réseau déjà prouvé sur EKS, US-006 AC6) ; US-033 AC1 (comparaison) et AC2 (KEDA d'Interactions) ; parcours Playwright sur le site déployé (configuration à écrire) | Faite (session `20261211T1309Z`, allumage à 13:08Z ; extinction et coût relevés avec US-005 AC2). **Fait** : US-003 AC8 (`main` de nouveau verte, run 48802157751) ; US-004 AC2 (24 min 42 s), AC9 (vert à 14:41Z après #97, #101, #106), AC10 (refus sur contrôle rouge) ; US-007 AC4 (refus), AC5 ; US-008 AC3, AC6, AC7, AC9 ; US-009 AC10 ; US-010 AC3 ; US-014 AC3, AC4 ; US-016 AC1 ; US-020 AC8 ; US-022 AC6 (par l'API) ; US-033 AC1, AC2 (réserve), AC3 ; Playwright sur le site déployé (21 tests verts). Correctifs : PR #103, #104 ; preuves : [PR #107](https://github.com/QVL-Collector/collector/pull/107) |

Ordre dans la session 2 : US-007 avant la clôture d'US-004, puisque AC9 d'US-004 se rejoue avec l'image publiée par la CI (décision du 2026-11-20).

AC après déploiement d'US déjà livrées : placés en session 2 (décision du 2026-12-07). US-027 AC5 est rejoué en plus après chaque tir de la session 3.

Décision ouverte (Martin) : exceptions Trivy pour CVE-2026-136270 (glibc) et CVE-2026-140044 (busybox) sur `fluent-bit` 5.2.1, `helm-controller` v1.7.2 et `source-controller` v1.10.2 ; RabbitMQ déjà monté en 4.3.8 ([PR #72](https://github.com/QVL-Collector/collector/pull/72)), à revérifier. Rien n'est ajouté à `.trivyignore` sans sa validation.

## Capacité

| Élément | Valeur |
|---|---|
| Sessions de travail disponibles | Plan : 3 jours calendaires, 30 points ([BACKLOG.md](../BACKLOG.md) § 2), dépassé |
| Engagé | Contenu propre : 15 points fermes, 4 coupables. Reports : 41 points (23 du sprint 1, 18 du sprint 2) |
| Part réservée à la dette | 20 % (cible) |
| Session AWS prévue (allumage / extinction) | 3 sessions (2 faites) |
| Réalisé au 2026-11-20 | 17 points livrés (US-028 à US-032) ; restent US-033 (2 points) et les 41 points reportés, dont US-004 en partie |

## Risques

| Risque | Probabilité | Impact | Parade |
|---|---|---|---|
| Contenu de la session 2 ou 3 trop large pour 4 h de lab | Forte | Fort : US reportées encore, budget | Ordre de coupe ci-dessous ; allumage chronométré (16 min mesurées) ; découpage en sessions supplémentaires |
| AC9 d'US-004 bloqué tant qu'US-007 ne publie pas l'image du front | Moyenne | Fort : ALB non ouvrable à Internet (AC10) | US-007 en tête de la session 2 |
| Clé KMS des Secrets EKS refusée par le lab | Faible (créée le 2026-11-20) | Moyen | Repli en exception documentée dans `.trivyignore` (US-004) |
| Densité : quatre services, Keycloak, RabbitMQ, Prometheus, Grafana, Fluent Bit, Flux sur les nœuds | Moyenne | Moyen | Quatre nœuds au plus (G4) ; demande CPU du broker à 500m (XP02) |
| Tests Vitest instables (US-008 AC10, US-025 AC5, US-008 AC2) | Levé le 2026-11-25 | Moyen : `ci-ok` rouge sans cause | DT-04 remboursée ([PR #55](https://github.com/QVL-Collector/collector/pull/55)) |
| Exceptions Trivy AWS-0053 et AWS-0040 échues le 2026-12-20 | Certaine si non renouvelées | Moyen : porte I6 rouge | Renouvellement ou solde avant l'échéance |

Ordre de coupe si le sprint déborde ([D02](../../docs/decisions/D02-decoupage-applicatif.md), [BACKLOG.md](../BACKLOG.md) § 5) : US-032 (déjà livrée), puis US-033 ; en dernier recours, repli P1 (non nécessaire : Interactions et Transactions sont livrés en local).

## Dette technique

| ID | Constat | Source (revue, audit, indicateur) | Impact | Remboursée (date, US) |
|---|---|---|---|---|
| DT-04 | Tests Vitest instables dans la suite complète : US-008 AC10, US-025 AC5, US-008 AC2 | Rapports de test d'US-030 et d'US-031 | Fiabilité de `ci-ok` | Oui, 2026-11-25, [PR #55](https://github.com/QVL-Collector/collector/pull/55) ([rapport](../../docs/rapports/tests/tests-instables-rapport.md)) ; aucun échec Playwright ni Vitest sur `main` depuis |
| DT-05 | Stockage, configuration, migrations et binaire de Transactions sans tests propres : prouvés par le banc de la Place de marché, invisibles pour I4 | Revue d'US-030, rapport de test d'US-032 | I4 sous-estimé pour Transactions (62,9 %, quatre paquets à 0 % sur `main`) | Non |
| DT-06 | Banc d'intégration de tout le système dans `cmd/place-de-marche`, tests Go à `-timeout 25m` | Audit d'architecture J6 ; I7 | Durée médiane de la CI sur `main` 11,9 min | Non (après soutenance) |
| DT-07 | Tests d'intégration Go instables sous charge (`TestUS021BoutEnBoutRevalidationSurPostgreSQLEtRabbitMQ`, `TestUS031GarantiesDeLaReservation`) | I7 (journaux de CI) | `ci-ok` rouge sans cause | Non (après soutenance) |
| DT-08 à DT-20 | Événements Keycloak (MO6), preuve US-020 AC8, exceptions Trivy à échéance, SEC-J6-02, mauvaises configurations KSV du chart, Dependabot, et dettes mineures des audits J6 | Audits J6, I6 | Voir le registre | Voir [analyse-dette.md](../../docs/mesures/analyse-dette.md) § 5 |

Dettes héritées : DT-01 ([sprint-1.md](sprint-1.md)), DT-02 et DT-03 ([sprint-2.md](sprint-2.md)) restent ouvertes ; DT-01 est réduite (relevé du sprint 3 tiré des artefacts et de l'API GitHub, JSON écrit) et DT-02 dispose d'une première référence mesurée sur `main`. Registre consolidé, priorités et décisions : [analyse-dette.md](../../docs/mesures/analyse-dette.md).

## Décisions prises pendant le sprint

| Date | Décision | Où elle est consignée |
|---|---|---|
| 2026-11-16 | Réservation par le vendeur de son propre article : 422, réponse identique à un article non réservable ; commission de 5 % du total, demi-centime arrondi vers le haut (US-030) | [D07](../../docs/decisions/D07-donnees.md), « Suivi » |
| 2026-11-16 | Pas de route « retirer » : le refus de modification d'un article réservé couvre le retrait ; statut `expiree` dérivé à la lecture avec l'horloge de Transactions, écart assumé avec « seule l'horloge de la base fait foi » de D07 (US-031) | [D07](../../docs/decisions/D07-donnees.md), « Suivi » |
| 2026-11-20 | EKS confirmé (XP01) | [D03](../../docs/decisions/D03-hebergement-orchestration.md), [PR #48](https://github.com/QVL-Collector/collector/pull/48) |
| 2026-11-20 | RabbitMQ confirmé avec réserves (XP02) ; Keycloak et liste blanche de l'ALB confirmés, un 400 de l'ALB accepté comme refus (XP03) | [XP02](../../docs/experimentations/XP02-canal-rabbitmq.md), [XP03](../../docs/experimentations/XP03-identite-exposition.md), [PR #49](https://github.com/QVL-Collector/collector/pull/49) ; D05, D06, D08 |
| 2026-11-20 | Exceptions Trivy AWS-0053 (ALB public) et AWS-0040 (API EKS publique) à échéance de 30 jours ; clé KMS persistante pour les Secrets EKS ; le front déployé sera l'image de la CI (US-007) | [D08](../../docs/decisions/D08-exposition-tls-domaine.md), [US-004](../US-004-environnement-aws-https.md) |
| 2026-11-20 | Audits d'architecture et de sécurité des sprints 1 à 3 regroupés en J6 (décision de pilotage) | Ce fichier, [sprint-1.md](sprint-1.md), [sprint-2.md](sprint-2.md) |

Autre fait du sprint : chaîne Go montée en 1.26.11 contre une vulnérabilité ([PR #41](https://github.com/QVL-Collector/collector/pull/41), 2026-11-13).

## Revue (démo)

Bilan établi le 2026-12-11 à partir des US, des rapports, des preuves de la session AWS 2 et de l'historique de `main` (46 PR fusionnées du 2026-11-13 au 2026-12-10). Pas de démonstration tenue en séance : les preuves citées sont les archives de `docs/mesures/`.

- **Parcours démontré** :
  - **En local** (tests sur PostgreSQL et RabbitMQ réels, rapports versionnés) : décision de publication diffusée à Interactions et notifiée au vendeur ([US-028](../../docs/rapports/tests/US-028-rapport-tests.md)) ; Interactions arrêté puis relancé sans notification perdue ([US-029](../../docs/rapports/tests/US-029-rapport-tests.md)) ; réservation d'un article publié par un appel synchrone authentifié ([US-030](../../docs/rapports/tests/US-030-rapport-tests.md)) ; une seule réservation pour un objet unique sous concurrence ([US-031](../../docs/rapports/tests/US-031-rapport-tests.md)) ; espace acheteur ([US-032](../../docs/rapports/tests/US-032-rapport-tests.md)).
  - **Sur EKS, session AWS 2 du 2026-12-09** (125 min, ≈ 0,79 $, `down` en 14 min, inventaire vide) : application complète déployée par Flux à partir d'images signées (US-007 AC3, AC4, AC9) ; cloisonnement du cluster, 163 contrôles ok et 0 ko (US-006 AC1 à AC7) ; journaux centralisés et métriques (US-014 AC2, AC5, AC6 ; US-015 AC1 à AC5) ; tir de charge avec vague de soumissions et perte d'un pod : p95 de la consultation 7,42 ms, 0 % d'erreurs, nouveau pod prêt en 21 s, remplaçant en 9 s, KEDA du Contrôle, nœud supplémentaire en 59 s (US-016 AC2 à AC6, US-017 AC1, AC3, US-026 AC1 à AC4) ; aucune double réservation pendant le tir (US-033 AC3) ; limitation de débit derrière l'ALB (US-027 AC4, AC5) ; garde-fous de coût (US-005 AC1, AC4, AC5, AC7 armé).
  - **Jalon J6** : audits d'architecture et de sécurité ([architecture](../../docs/audits/audit-architecture-2026-12-09.md), [sécurité](../../docs/audits/audit-securite-2026-12-09.md)) ; le jour même, architecture v1.1 ([PR #80](https://github.com/QVL-Collector/collector/pull/80)) et correction de SEC-J6-01, -03, -04 et -05 ([#81](https://github.com/QVL-Collector/collector/pull/81), [#84](https://github.com/QVL-Collector/collector/pull/84), [#85](https://github.com/QVL-Collector/collector/pull/85)) ; 0 alerte Dependabot ouverte depuis le 2026-12-09.
  - **Sur EKS, session AWS 3 du 2026-12-11** (preuves : [PR #107](https://github.com/QVL-Collector/collector/pull/107)) : HTTPS 200 en 24 min 42 s (US-004 AC2) ; contrôle après déploiement vert à 14:41Z après les exceptions limitées par image [#97](https://github.com/QVL-Collector/collector/pull/97), [#101](https://github.com/QVL-Collector/collector/pull/101), [#106](https://github.com/QVL-Collector/collector/pull/106) (US-004 AC9), ouverture de l'ALB refusée tant qu'il était rouge (AC10) ; tir depuis le poste à travers l'ALB : 89 707 requêtes, p95 101,3 ms, 0 % d'erreurs, code 0 (US-016 AC1) ; KEDA d'Interactions de 1 à 2 consommateurs pendant la vague, retour à 1 (US-033 AC2, avec réserve) ; étalonnage p95 9,13 ms contre 7,42 ms au tir à quatre services (US-033 AC1) ; réservation pendant le tir, 409 au second acheteur, aucune double réservation en base (US-033 AC3) ; refus d'une empreinte non signée et retour arrière automatique de Flux (US-007 AC4, AC5) ; incident retrouvé dans CloudWatch par son identifiant de corrélation (US-014 AC3, AC4) ; CSP limitée au bucket et aucune URL présignée dans les journaux (US-020 AC8) ; comptes de démonstration, rotation du jeton de rafraîchissement et OTP de l'admin par l'API (US-008 AC3, AC6 ; US-022 AC6) ; rôles de la base (US-009 AC10) ; double amorçage sans doublon (US-010 AC3) ; Playwright sur le site déployé, 21 tests verts. `main` de nouveau verte après la toolchain go1.26.12 ([#104](https://github.com/QVL-Collector/collector/pull/104)) : démonstration BP3 complète (US-003 AC8).
- **Écarts constatés par rapport à l'objectif** (état au 2026-12-10 ; ceux levés par la session AWS 3 sont marqués) :
  - le troisième profil de mise à l'échelle n'est pas démontré : le seuil KEDA d'Interactions n'a pas été franchi pendant le tir (US-033 AC2) ; **levé le 2026-12-11**, avec réserve (délai seuil → second consommateur non isolé par la mesure dédiée) ;
  - le tir est parti du cluster, pas du poste à travers l'ALB comme le prévoit D13 (US-016 AC1) ; la comparaison de non-régression (US-033 AC1) n'est pas faite ; **levés le 2026-12-11** ;
  - contrôle après déploiement rouge sur l'analyse de quatre images tierces (US-004 AC9) : CVE publiées après la préparation ; exceptions acceptées le 2026-12-11 par décision déléguée ([PR #97](https://github.com/QVL-Collector/collector/pull/97), puis [#101](https://github.com/QVL-Collector/collector/pull/101) et [#106](https://github.com/QVL-Collector/collector/pull/106) pour les failles relevées en session 3) ; **contrôle vert le 2026-12-11** ;
  - mesure d'allumage (US-004 AC2) non retenue : `up.sh` relancé après six correctifs de déploiement ([#71](https://github.com/QVL-Collector/collector/pull/71), [#74](https://github.com/QVL-Collector/collector/pull/74)) ; **remesurée le 2026-12-11 : 24 min 42 s** ;
  - AC d'environnement d'US déjà livrées non joués en session 2 : US-008 (AC3, AC6 à AC9), US-009 AC10, US-010 AC3, US-022 AC6, US-030 AC7 ; **joués le 2026-12-11** sauf US-008 AC8 (contrôle du realm en CI) et US-030 AC7 ;
  - I1 toujours non mesuré ; I7 en alerte (réussite sur `main` 45,7 %, durée médiane 11,9 min) ([relevé](../../docs/mesures/indicateurs-sprint-3.md)).
- **US non livrées et motif** :
  - contenu propre : **US-033** (2 points) en cours au 2026-12-10, AC1 et AC2 en session AWS 3 (livrée le 2026-12-11) ; **US-030** livrée sans son AC7 sur AWS ;
  - **après la session AWS 3 du 2026-12-11** : passées à « Livrée » US-004, US-010, US-014, US-020, US-022 et US-033 (réserve sur AC2). Restent ouverts : US-005 AC2 (destruction automatique G1, en démonstration) et AC3 ; US-007 AC1, AC2, AC6 à AC8 (preuves à consigner) ; US-008 AC8 ; US-009 AC5 ; US-016 AC7 (relecture à tracer) ; US-030 AC7 ; validation de Martin pour US-006, US-015, US-017 et US-026 ;
  - au 2026-12-10, reports des sprints 1 et 2 (41 points) : aucune US terminée, toutes avancées en session 2. Restaient, pour la session 3 ([session-aws-3.md](../../docs/processus/session-aws-3.md)) : US-004 AC2 et AC9, US-005 AC2 et AC3, US-007 AC5, US-008 AC3 et AC6 à AC9, US-009 AC10, US-010 AC3, US-014 AC3 et AC4, US-016 AC1, US-020 AC8 (CSP et journaux), US-022 AC6. Motif commun : preuves possibles seulement sur AWS, deux sessions faites sur trois ;
  - US-017 AC2 est fait par ce relevé (I3 = 0 % inscrit dans [indicateurs-sprint-3.md](../../docs/mesures/indicateurs-sprint-3.md)) : tous les AC d'US-017 sont prouvés ;
  - US-006, US-015 et US-026 ont tous leurs AC prouvés (US-026 AC5 sur k3d) ; il manque la validation de Martin pour les passer à « Livrée ».
- **Ordre de coupe** : US-032 non coupée (livrée) ; US-033 réduite de fait à AC3 au 2026-12-10, puis complétée le 2026-12-11. Repli P1 non nécessaire.

## Rétrospective

Constats factuels, tirés des sessions AWS 1 et 2 ([sessions.csv](../../docs/mesures/sessions.csv), [US-004](../US-004-environnement-aws-https.md)), de l'historique de la CI et des audits J6. Ressenti personnel : **à compléter par Martin**. Actions : propositions, **à valider par Martin**.

| À garder | À améliorer | Action pour le sprint suivant |
|---|---|---|
| Répétition sur k3d avant AWS (six tirs le 2026-12-07) : la session 2 a couvert le contenu prévu pour la session 3 (US-014 à US-017, US-026, US-033 AC3) | Six défauts de déploiement découverts seulement sur AWS en session 2 (valeurs Flux sans saut de ligne final, `spec.ignore` qui écartait `env/demo`, `PHOTOS_BUCKET` non transmis, CSP sans l'origine des photos, jeton admin de 60 s, amorçage sans photo refusé) : `up` relancé, mesure d'US-004 AC2 perdue | Proposition : rendre et analyser le chart avec les valeurs AWS en CI (fait par [#91](https://github.com/QVL-Collector/collector/pull/91)) et jouer l'amorçage avec photos sur k3d avant chaque session |
| Preuves scriptées, une commande par AC, sortie masquée et archivée ([preuves-session-3.sh](../../tools/README.md), [#83](https://github.com/QVL-Collector/collector/pull/83)) ; journal des sessions et des coûts tenu (cumul ≈ 1,12 $) | Recherche CloudWatch d'US-020 AC8 en échec par conversion de chemin de Git Bash : preuve perdue en session 2 | `MSYS_NO_PATHCONV=1` et profil explicite dans les commandes de preuve (intégré à [session-aws-3.md](../../docs/processus/session-aws-3.md)) |
| Portes de sécurité qui bloquent vraiment : govulncheck (2026-11-13), Trivy fs (2026-12-07), images tierces au contrôle après déploiement ; 0 alerte Dependabot ouverte depuis le 2026-12-09 | Images tierces rouges par des CVE publiées entre la préparation et la session ; décision sur les exceptions attendue du 2026-12-09 au 2026-12-11 (US-004 AC9) | Proposition : lancer l'analyse des images tierces la veille de chaque session et trancher les exceptions avant l'allumage |
| Audits J6 suivis de correctifs le jour même : 4 constats de sécurité sur 7 et 5 constats d'architecture remboursés le 2026-12-09 | Six PR ouvertes du 2026-11-23 au 2026-11-25 fusionnées ensemble le 2026-12-07, puis rafale de fusions le 2026-12-09 : 13 runs de `main` annulés avant tout job (1 le 2026-12-07, 12 le 2026-12-09), 4 publications en échec (3 par clé de déploiement absente le 2026-12-07, 1 par `unknown blob` le 2026-12-09) | Proposition : fusionner au fil de l'eau, une PR après le run `main` vert de la précédente |
| Instabilité des tests front traitée à la cause (DT-04, [#55](https://github.com/QVL-Collector/collector/pull/55)) : plus aucun échec Playwright ni Vitest sur `main` après le 2026-11-25 | CI 3,6 fois plus lente (médiane 3,3 → 11,9 min sur `main`) ; tests Go d'intégration en échec sans lien avec le changement (DT-06, DT-07) | Après soutenance : DT-06 puis DT-07 ([analyse-dette.md](../../docs/mesures/analyse-dette.md) § 6) |
| — | Relevés d'indicateurs manuels trois sprints de suite ; I1 jamais mesuré | Après soutenance : DT-01, en reprenant les commandes du relevé du sprint 3 |

## Indicateurs relevés

Relevé détaillé : [indicateurs-sprint-3.md](../../docs/mesures/indicateurs-sprint-3.md) ([JSON](../../docs/mesures/indicateurs-sprint-3.json)). Analyse de la dette J6 : [analyse-dette.md](../../docs/mesures/analyse-dette.md).

| Indicateur | Valeur | Tendance | Axe d'amélioration |
|---|---|---|---|
| I1 — AC couverts par un test vert | Non mesuré ; AC sans preuve au 2026-12-10 : AC d'environnement d'US-008, US-020, US-022, US-030, US-033 ; parmi eux, après la session 3, restent US-008 AC8 et US-030 AC7 | Non calculable | DT-01 |
| I2 — Latence p95 et mise à l'échelle | p95 7,42 ms ; nouveau pod prêt en 21 s ; nœud en 59 s (tir depuis le cluster) ; session 3, depuis le poste à travers l'ALB : p95 101,3 ms, 0 % d'erreurs | Référence | Mesure client faite le 2026-12-11 (US-016 AC1) ; garder le tir depuis le poste comme référence |
| I3 — Fiabilité sous perte d'instance | 0 % d'erreurs ; remplaçant en 9 s ; 0 écarté ; perdus non mesurés | Référence | Requête SQL des perdus après le tir |
| I4 — Couverture par service | `libs/platform` 59,2 % ; Transactions 62,9 % ; Contrôle 69,5 % ; Interactions 74,6 % ; Place de marché 86,1 % ; front 87,25 % (sur `main`) | Première mesure sur `main` | `libs/platform/broker` et `outbox` ; Transactions (DT-05) ; porte (DT-02) |
| I5 — Complexité cognitive et duplication | 0 nouvelle fonction Go > 15 ; reste non mesuré | Non calculable | DT-03 |
| I6 — Vulnérabilités et exceptions | 0 bloquant ; 0 Dependabot ouverte ; 29 exceptions, 0 échue | Exceptions en hausse | Échéances du 2026-12-20 et du 2026-12-23 (DT-17) |
| I7 — Livraison (DORA réduit) | Réussite `main` 45,7 % (63,6 % hors annulations) ; délai PR → `main` vert 0,43 h ; durée médiane 11,9 min ; 4 relances | Défavorable | Banc d'intégration de la Place de marché (DT-06, DT-07) |
| Vélocité (points livrés) | 17 points du contenu propre (US-028 à US-032) ; reports : 0 US terminée sur 41 points | Non comparable (blocage AWS) | Session AWS 3 |

## Clôture

- [x] Audits : regroupés en J6 (décision de pilotage) : [architecture](../../docs/audits/audit-architecture-2026-12-09.md), [sécurité](../../docs/audits/audit-securite-2026-12-09.md)
- [ ] Documentation touchée à jour
- [ ] US livrées mergées sur `main`, branches mergées supprimées
- [ ] Infrastructure éteinte, aucune ressource restante (`tools/status.sh --strict`)

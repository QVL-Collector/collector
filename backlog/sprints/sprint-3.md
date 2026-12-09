# Sprint 3 — Diffusion vers Interactions, réservation par Transactions, rattrapage AWS

Processus et cérémonies : [developpement.md](../../docs/processus/developpement.md). Clôture : [PILOTAGE.md](../../docs/PILOTAGE.md) § 3.4. Backlog : [BACKLOG.md](../BACKLOG.md).

| Champ | Valeur |
|---|---|
| Jalon | J5 bis |
| Dates | 2026-11-13 (premier merge) → 2026-12-10 (J6, fin fixée par Martin le 2026-12-07). Prévues au plan : 2026-11-15 → 2026-11-17 |
| Statut | En cours |

## Objectif

À la fin du sprint, les quatre services de l'option P2 tournent sur EKS : la décision de publication est diffusée à Interactions et notifiée au vendeur sans perte, un acheteur réserve un article publié par un appel synchrone authentifié, et la charge, la perte d'instance et le troisième profil de mise à l'échelle sont démontrés sur l'environnement managé (C2, C3, C5, C8, avec C6 et C7).

Contenu de [D02](../../docs/decisions/D02-decoupage-applicatif.md), « Découpage indicatif en sprints », ligne S3 : diffusion de « décision de publication » vers Interactions minimal et notification au vendeur ; Transactions réduit à la réservation, appel synchrone authentifié, espace acheteur ; tests de contrat, de concurrence et négatifs de service à service ; Interactions arrêté puis relancé sans perte (ENF-12) ; troisième profil de mise à l'échelle ; tir sur la consultation rejoué en non-régression avec les quatre services.

S'y ajoutent les US des sprints 1 et 2 reportées faute d'AWS ([sprint-1.md](sprint-1.md), [sprint-2.md](sprint-2.md)).

## US engagées

Statuts au 2026-12-09 (après la session AWS 2).

### Contenu propre au sprint 3

| US | Titre | Fonction(s) | Engagement | Statut | Dépend de | PR |
|---|---|---|---|---|---|---|
| [US-030](../US-030-reserver-article.md) | Réserver un article publié | Back, Front, DevOps | Ferme | Livrée partiellement, AC AWS à prouver (AC7 : refus par politique réseau prouvé sur EKS le 2026-12-09, appel depuis Internet à tracer) | US-006, US-008, US-010 | [#45](https://github.com/QVL-Collector/collector/pull/45) |
| [US-031](../US-031-garanties-reservation.md) | Garantir qu'un objet unique n'est réservé qu'une fois | Back | Ferme | Livrée | US-030 | [#46](https://github.com/QVL-Collector/collector/pull/46) |
| [US-028](../US-028-notification-vendeur.md) | Être notifié de la décision de publication | Back, Front, DevOps | Ferme | Livrée | US-011, US-013, US-025 | [#37](https://github.com/QVL-Collector/collector/pull/37) |
| [US-029](../US-029-reprise-interactions.md) | Aucune notification perdue quand Interactions est arrêté | Back, DevOps | Ferme | Livrée | US-028 | [#38](https://github.com/QVL-Collector/collector/pull/38) |
| [US-032](../US-032-espace-acheteur.md) | Suivre ses réservations dans l'espace acheteur | Back, Front | Coupable | Livrée | US-031 | [#47](https://github.com/QVL-Collector/collector/pull/47) |
| [US-033](../US-033-non-regression-quatre-services.md) | Rejouer la charge avec les quatre services | DevOps, Test | Coupable | En cours : AC3 prouvé sur EKS le 2026-12-09 ; AC1 (comparaison) et AC2 (KEDA d'Interactions non déclenché) restent | US-016, US-028, US-030 | — |

### Reportées des sprints 1 et 2

| US | Titre | Sprint d'origine | Statut | Session AWS | PR |
|---|---|---|---|---|---|
| [US-004](../US-004-environnement-aws-https.md) | Allumer, exposer en HTTPS et éteindre l'environnement AWS | 1 | En cours : AC4 mesuré deux fois (14 min le 2026-12-09) ; restent AC2 (à remesurer, `up` relancé) et AC9 (4 images tierces rouges, exceptions en attente de Martin) | 1, 2 (faites) | [#50](https://github.com/QVL-Collector/collector/pull/50) (partiel) |
| [US-005](../US-005-garde-fous-cout.md) | Garde-fous de coût | 1 | En cours : AC1, AC4, AC5 prouvés, AC7 armé ; restent AC2 (G1 déclenché), AC3 (`--prolonger`) | 2 (faite), suivante | — |
| [US-006](../US-006-cloisonnement-cluster.md) | Cloisonnement du cluster | 1 | En cours : AC1 à AC7 prouvés sur EKS le 2026-12-09 (163 ok, 0 ko) | 2 (faite) | — |
| [US-007](../US-007-livraison-images-signees-flux.md) | Livraison continue : images signées et Flux | 1 | En cours : AC3, AC4 (chemin passant), AC9 prouvés sur EKS ; reste AC5 (retour arrière) | 2 (faite), suivante | — |
| [US-008](../US-008-connexion-keycloak.md) | Se connecter par le serveur d'autorisation : AC d'environnement | 1 | Livrée partiellement, AC AWS à prouver (AC3, AC6 à AC9) ; non joués en session 2 | Suivante | [#15](https://github.com/QVL-Collector/collector/pull/15) |
| [US-009](../US-009-brouillon-article-vendeur.md) | Créer et modifier un brouillon d'article : AC d'environnement | 1 | Livrée côté back ; AC5, AC10, AC11 à faire (AC10 non joué en session 2) | Suivante (AC10) | [#14](https://github.com/QVL-Collector/collector/pull/14) |
| [US-010](../US-010-catalogue-public.md) | Consulter le catalogue public : AC d'environnement | 1 | Livrée partiellement : AC5 prouvé le 2026-12-09 ; reste AC3 | 2 (faite), suivante | [#6](https://github.com/QVL-Collector/collector/pull/6) |
| [US-014](../US-014-journaux-centralises.md) | Journaux centralisés et corrélés (partie DevOps) | 1 | En cours : AC2, AC5, AC6 prouvés sur AWS ; restent AC3 (incident) et AC4 (audit réel) | 2 (faite), suivante | — |
| [US-015](../US-015-metriques-tableaux-de-bord.md) | Métriques et tableaux de bord | 2 | En cours : AC1 à AC5 prouvés sur AWS (alerte d'outbox sur k3d seulement) | 2 (faite) | — |
| [US-016](../US-016-montee-en-charge-catalogue.md) | Absorber un pic de visiteurs sur le catalogue | 2 | En cours : AC2 à AC6 prouvés sur EKS (Cluster Autoscaler compris) ; restent AC1 depuis le poste, AC7 (relecture) | 2 (faite), suivante | — |
| [US-017](../US-017-perte-instance-sous-charge.md) | Rester disponible quand une instance tombe sous charge | 2 | En cours : AC1, AC3, AC4 prouvés sur EKS (remplaçant en 9 s, 0 % d'erreurs) ; AC2 (I3) à la clôture | 2 (faite) | — |
| [US-020](../US-020-photo-securisee.md) | Ajouter une photo à un article, en toute sécurité | 2 | En cours : code livré ; AC8 bucket conforme, CSP corrigée par #74 et journaux à revérifier | 2 (faite), suivante | [#59](https://github.com/QVL-Collector/collector/pull/59) |
| [US-026](../US-026-controle-echelle-file.md) | Absorber une vague de soumissions (KEDA sur le Contrôle) | 2 | En cours : AC1 à AC4 prouvés sur EKS, AC5 sur k3d | 2 (faite) | — |

## Plan des sessions AWS

Session de 4 h au plus (Learner Lab), `down.sh` terminé avant « End Lab ». Journal : [sessions.csv](../../docs/mesures/sessions.csv), coûts : [couts.csv](../../docs/mesures/couts.csv).

| Session | Date | Contenu | Résultat |
|---|---|---|---|
| 1 | 2026-11-20 | US-004 : `bootstrap.sh`, premier `up` (HTTPS 200 en 16 min), contrôle après déploiement, `down` (9 min, inventaire vide) | Faite : 58 min, ≈ 0,33 $ ; AC9 rouge (image nginx provisoire) |
| 2 | 2026-12-09 | Prévu : fin d'US-004, US-005, US-006, US-007, AC AWS d'US-008, US-009, US-010, US-030 AC7, US-027 AC4 et AC5, US-022 AC6, Playwright. **Contenu de la session 3 avancé** : US-014, US-015, US-016, US-017, US-020 (AC8), US-026, US-033 | Faite : 125 min, ≈ 0,79 $ (cumul ≈ 1,12 $), `down` en 14 min, inventaire vide. **Fait** : US-004 AC4, AC7, AC8, AC11 ; US-005 AC1, AC4, AC5, AC7 (armé) ; US-006 AC1 à AC7 ; US-007 AC3, AC4, AC9 ; US-010 AC5 ; US-014 AC2, AC5, AC6 ; US-015 AC1 à AC5 ; US-016 AC2 à AC6 (R7 levé) ; US-017 AC1, AC3 ; US-020 AC8 (bucket) ; US-026 AC1 à AC4 ; US-027 AC4, AC5 ; US-033 AC3. Contrôle après déploiement rouge (X20 `analyse-image`, 4 images tierces). Correctifs : PR #71, #72, #74 |
| 3 | À fixer | **Reste à faire** : US-004 AC2 (mesure propre) et AC9 (après décision sur CVE-2026-136270 et CVE-2026-140044) ; US-005 AC2 (G1 déclenché sans `down`) et AC3 (`--prolonger`) ; US-007 AC5 (retour arrière) ; US-008 AC3, AC6 (comptes de démonstration, rejeu du jeton de rafraîchissement) et AC7 à AC9 ; US-009 AC10 (refus de la base) ; US-010 AC3 (amorçage idempotent) ; US-014 AC3, AC4 ; US-016 AC1 depuis le poste ; US-020 AC8 (CSP après #74, URL présignées dans les journaux) ; US-022 AC6 (OTP admin dans le navigateur, Martin) ; US-030 AC7 (appel de « réserver » depuis Internet à tracer ; refus par la politique réseau déjà prouvé sur EKS, US-006 AC6) ; US-033 AC1 (comparaison) et AC2 (KEDA d'Interactions) ; parcours Playwright sur le site déployé (configuration à écrire) | — |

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
| Tests Vitest instables (US-008 AC10, US-025 AC5, US-008 AC2) | Moyenne | Moyen : `ci-ok` rouge sans cause | DT-04, branche `test/tests-instables` |
| Exceptions Trivy AWS-0053 et AWS-0040 échues le 2026-12-20 | Certaine si non renouvelées | Moyen : porte I6 rouge | Renouvellement ou solde avant l'échéance |

Ordre de coupe si le sprint déborde ([D02](../../docs/decisions/D02-decoupage-applicatif.md), [BACKLOG.md](../BACKLOG.md) § 5) : US-032 (déjà livrée), puis US-033 ; en dernier recours, repli P1 (non nécessaire : Interactions et Transactions sont livrés en local).

## Dette technique

| ID | Constat | Source (revue, audit, indicateur) | Impact | Remboursée (date, US) |
|---|---|---|---|---|
| DT-04 | Tests Vitest instables dans la suite complète : US-008 AC10, US-025 AC5, US-008 AC2 | Rapports de test d'US-030 et d'US-031 | Fiabilité de `ci-ok` | En cours (branche `test/tests-instables`) |
| DT-05 | Stockage, configuration, migrations et binaire de Transactions sans tests propres : prouvés par le banc de la Place de marché, invisibles pour I4 | Revue d'US-030, rapport de test d'US-032 | I4 sous-estimé pour Transactions | Non |

Dettes ouvertes héritées : DT-01 ([sprint-1.md](sprint-1.md)), DT-02 et DT-03 ([sprint-2.md](sprint-2.md)).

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

- Parcours démontré :
- Écarts constatés par rapport à l'objectif :
- US non livrées et motif :

## Rétrospective

| À garder | À améliorer | Action pour le sprint suivant |
|---|---|---|
| | | |

## Indicateurs relevés

Relevé détaillé : [indicateurs-sprint-3.md](../../docs/mesures/indicateurs-sprint-3.md) (à produire à la clôture).

| Indicateur | Valeur | Tendance | Axe d'amélioration |
|---|---|---|---|
| | | | |

## Clôture

- [x] Audits : regroupés en J6 (décision de pilotage) : [architecture](../../docs/audits/audit-architecture-2026-12-09.md), [sécurité](../../docs/audits/audit-securite-2026-12-09.md)
- [ ] Documentation touchée à jour
- [ ] US livrées mergées sur `main`, branches mergées supprimées
- [ ] Infrastructure éteinte, aucune ressource restante (`tools/status.sh --strict`)

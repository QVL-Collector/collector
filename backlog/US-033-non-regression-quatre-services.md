# US-033 — Rejouer la charge avec les quatre services et ajuster Interactions à sa file

| Champ | Valeur |
|---|---|
| Epic | E4 Exploitation, charge et disponibilité |
| Statut | En cours : AC3 prouvé sur EKS le 2026-12-09 ; AC1 (comparaison) et AC2 (Interactions) à faire |
| Sprint | 3 (J5 bis) |
| Engagement | Coupable (ordre de coupe S3 n° 2, D02) |
| Estimation | 2 points |
| Dépend de | US-016, US-028, US-030 |
| Fonction(s) | DevOps, Test |
| Service | Plateforme, Interactions |
| Critères grille | C5, C6 |
| Exigences | ENF-14, ENF-15, ENF-16 |
| Branche | `feat/US-033-non-regression-quatre-services` |

## Récit

En tant que Lead Developer, je veux vérifier que l'ajout d'Interactions et de Transactions n'a pas dégradé la montée en charge, et montrer un troisième profil de mise à l'échelle, afin de présenter en soutenance une plateforme complète et mesurée.

## Critères d'acceptation

### Fonctionnels

- **AC1** — Given les quatre services déployés, When le tir de consultation d'US-016 est rejoué avec les mêmes seuils, Then k6 se termine avec un code de sortie nul et les mesures sont comparées à celles du sprint 2 dans le relevé d'indicateurs.
- **AC2** — Given Interactions à 1 consommateur, When la longueur de sa file dépasse le seuil KEDA pendant une vague de décisions, Then un second consommateur est prêt en 60 secondes au plus, puis le service revient à 1 après vidage.
- **AC3** — Given une réservation pendant le tir, When le tir se termine, Then aucune double réservation n'est constatée en base.

## Sécurité

Aucune exigence ES nouvelle ; les plafonds de mise à l'échelle (ES-29) restent appliqués.

## Tests attendus

| Type | Outil | Ce qui est prouvé | Fonction |
|---|---|---|---|
| Charge | k6, Prometheus, Grafana | AC1, AC2 | DevOps (tir), Test (scénario) |
| Contrôle SQL | Requête de comptage | AC3 | Test |

## Hors périmètre

- Tir sur la réservation : chaque réservation consomme un objet unique (D02) ; la double réservation est prouvée par le test de concurrence d'US-031.

## Décisions liées

- [D02](../docs/decisions/D02-decoupage-applicatif.md) (sprint 3) · [D13](../docs/decisions/D13-strategie-tests-charge.md)

## Avancement (préparation hors ligne du 2026-12-07)

Livrables : même tir que US-016 (`tools/demo.sh`, mêmes seuils), `ScaledObject` d'Interactions (1 à 2, longueur de `interactions.publication-decidee`), contrôle SQL des réservations qui se chevauchent (`tools/demo.sh --reservations`). Rapport : [US-016-017-026-033-rapport-tests.md](../docs/rapports/tests/US-016-017-026-033-rapport-tests.md).

| AC | État | Preuve ou reste à faire |
|---|---|---|
| AC1 | Prêt ; mesure en session AWS 3 | Tir identique à US-016. Aucune mesure du sprint 2 n'existe (US-016 jamais jouée sur AWS) : **la référence est l'étalonnage de la session 3** (étape « Étalonnage » du déroulé, `demo.sh --perte aucune --sans-vague`, décision de Martin du 2026-12-07) ; le tir principal à quatre services lui est comparé dans le relevé d'indicateurs (p95, taux d'erreurs, débit) |
| AC2 | Prouvé sur k3d (seuil local 1) ; mesure AWS en session 3 | 2 consommateurs prêts au relevé où la file dépasse le seuil, retour à 1 après vidage. **`seuilFile` 2** (décision de Martin du 2026-12-07, valeur du chart) : la file d'Interactions n'a pas dépassé 4 en local, le seuil 20 ne serait jamais franchi |
| AC3 | Outillé ; preuve en session AWS | Requête de comptage des commandes d'un même article dont les fenêtres de réservation se chevauchent (rôle de migration, Job éphémère) : 0 sur k3d, mais le tir local ne passe aucune commande. AWS : une réservation faite pendant le tir, puis `demo.sh --reservations` |

## Session AWS 2 du 2026-12-09

Tir `2026-12-09T1632Z-aws` ([evenements.md](../docs/mesures/charge/2026-12-09T1632Z-aws/evenements.md)), quatre services déployés.

| AC | Résultat sur EKS |
|---|---|
| AC1 | Code 0 (89 808 requêtes, p95 7,4 ms, 0 % d'erreurs) ; tir d'étalonnage non joué : comparaison au relevé d'indicateurs **à faire** (référence à fixer) |
| AC2 | **Non observé** : Interactions resté à 1 consommateur, sa file n'a pas franchi le seuil pendant ce tir. À rejouer avec une vague de décisions suffisante |
| AC3 | `demo.sh --reservations` : aucune double réservation (constat de session, sortie non archivée) |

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
| Rapport de test | [US-016-017-026-033-rapport-tests.md](../docs/rapports/tests/US-016-017-026-033-rapport-tests.md) (k3d ; EKS le 2026-12-09) |
| Rapport de revue de code | [US-016-017-026-033-revue-code.md](../docs/rapports/revues/US-016-017-026-033-revue-code.md) (retours traités le 2026-12-07) |
| Validation Martin | AAAA-MM-JJ |
| Livraison (PR / merge) | |

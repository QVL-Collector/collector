# US-033 — Rejouer la charge avec les quatre services et ajuster Interactions à sa file

| Champ | Valeur |
|---|---|
| Epic | E4 Exploitation, charge et disponibilité |
| Statut | Livrée : AC1 à AC3 prouvés sur EKS le 2026-12-11, avec une réserve sur AC2 (délai seuil → second consommateur non isolé par la mesure dédiée) |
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

## Session AWS 3 du 2026-12-11

Tir à quatre services depuis le poste `2026-12-11T1400Z-aws` ([evenements.md](../docs/mesures/charge/2026-12-11T1400Z-aws/evenements.md), [suivi.csv](../docs/mesures/charge/2026-12-11T1400Z-aws/suivi.csv)) et tir d'étalonnage `2026-12-11T1420Z-aws` ([evenements.md](../docs/mesures/charge/2026-12-11T1420Z-aws/evenements.md)).

| AC | Résultat sur EKS |
|---|---|
| AC1 | Étalonnage (source cluster, sans vague ni perte) : code 0, seuils d'US-016 respectés ; 89 791 requêtes, 203,1 req/s, p95 9,13 ms, médiane 2,77 ms, 0 % d'erreurs. Comparé au tir à quatre services du 2026-12-09 (p95 7,42 ms, mêmes seuils, code 0) dans le [relevé d'indicateurs](../docs/mesures/indicateurs-sprint-3.md) ([etalonnage-2026-12-11.txt](../docs/mesures/US-033/etalonnage-2026-12-11.txt)) |
| AC2 | **Vert avec réserve.** Pendant la vague du tir depuis le poste, Interactions passe de 1 à 2 consommateurs prêts (relevé de 14:08:06 de `suivi.csv`), délai seuil franchi → 2 prêts : 0 s, 67 s après le début de la vague (≤ 60 s) ; retour à 1 au relevé de 14:10:56. Mesure dédiée (table `notification` verrouillée 90 s) : file montée à 1 180 au-dessus du seuil (2), vidée après la levée du verrou, retour à 1 consommateur 59 s après ; mais Interactions était déjà à 2 consommateurs au début de cette mesure (contrôle `depart` rouge), qui n'isole donc pas le délai seuil → second consommateur ([interactions-keda-2026-12-11.txt](../docs/mesures/US-033/interactions-keda-2026-12-11.txt)) |
| AC3 | Réservation pendant le tir : acheteur 1 201 (commande créée), acheteur 2 sur le même article 409, nouvel essai de l'acheteur 1 200 (même commande), fiche publique `reserve=true` ([reservation-pendant-tir-2026-12-11.txt](../docs/mesures/US-033/reservation-pendant-tir-2026-12-11.txt)). Après le tir : 1 commande en base, 0 fenêtre de réservation qui se chevauche ([double-reservation-2026-12-11.txt](../docs/mesures/US-033/double-reservation-2026-12-11.txt)) |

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

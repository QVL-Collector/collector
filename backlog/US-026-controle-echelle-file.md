# US-026 — Absorber une vague de soumissions en ajustant le Contrôle à la file

| Champ | Valeur |
|---|---|
| Epic | E4 Exploitation, charge et disponibilité |
| Statut | Livrée : AC1 à AC4 prouvés sur EKS le 2026-12-09, AC5 sur k3d ; validée par Martin le 2026-12-14 |
| Sprint | 2 (J5), reportée au sprint 3 (session AWS 3, [sprint-3.md](sprints/sprint-3.md)) |
| Engagement | Coupable (ordre de coupe S2 n° 2, D01 : vague de soumissions en premier) |
| Estimation | 3 points |
| Dépend de | US-016, US-024 ; X8 validé par XP01 |
| Fonction(s) | DevOps, Test (scénario) |
| Service | Contrôle, Plateforme |
| Critères grille | C5 |
| Exigences | ENF-15, ENF-16 |
| Branche | `feat/US-026-controle-echelle-file` |

## Récit

En tant que vendeur, je veux que mon article soit contrôlé rapidement même pendant une vague de soumissions après un salon, afin de le voir publié sans attendre, sans ralentir la consultation du catalogue.

## Critères d'acceptation

### Fonctionnels

- **AC1** — Given le Contrôle à 1 consommateur, When la longueur de sa file dépasse le seuil KEDA pendant une vague de soumissions, Then au moins 2 consommateurs sont prêts en 60 secondes au plus, 3 au plus.
- **AC2** — Given la file vidée, When la période de refroidissement est écoulée, Then le Contrôle revient à 1 consommateur.
- **AC3** — Given la vague de soumissions, When elle est jouée en même temps que le tir sur le catalogue, Then le p95 de la consultation reste inférieur à 500 ms.
- **AC4** — Given `tools/demo.sh`, When le palier « vague de soumissions » est atteint, Then il utilise des jetons de vendeurs de test obtenus juste avant le tir, un vendeur par utilisateur virtuel, dans un fichier hors dépôt.

### Non fonctionnels

- **AC5 (Sécurité)** — Given l'identité de KEDA sur le broker, When ses droits sont relus, Then elle ne peut que lire la longueur des files, sans lire ni publier de message.

## Sécurité

| Exigence | Comment l'US la sert | AC |
|---|---|---|
| ES-38 | Identité de KEDA en lecture de métriques seule | AC5 |
| ES-06 | Jetons de tir hors dépôt | AC4 |

Mesures : MC4, MT5.

## Tests attendus

| Type | Outil | Ce qui est prouvé | Fonction |
|---|---|---|---|
| Charge | k6, Grafana | AC1 à AC4 | DevOps (tir), Test (scénario) |
| Sécurité négative | Publication avec l'identité de KEDA | AC5 | Test |

## Hors périmètre

- Troisième profil de mise à l'échelle (Interactions) : US-033.

## Décisions liées

- [D03](../docs/decisions/D03-hebergement-orchestration.md) (X8) · [D13](../docs/decisions/D13-strategie-tests-charge.md) (MT5)

## Avancement (préparation hors ligne du 2026-12-07)

Livrables : KEDA 2.21.1 installé par `tools/up-flux.sh` (namespace `keda`, images épinglées par empreinte, Secrets lus dans `keda` seul : `rbac.enabledCustomScaledRefKinds: false` et `restrict.secret`, prouvé par `auth can-i get secrets` = `no` hors `keda` et contrôlé par X20 `droits-keda` ; entrée refusée par défaut sauf 6443, 9443 et 9666 ; sortie sans IMDS), `ScaledObject` du Contrôle (1 à 3, longueur de `controle.demandes`, `ClusterTriggerAuthentication` `canal-supervision`, aucun secret en clair), `tests/charge/soumissions.js`, `tests/charge/jetons-vendeurs.sh`, palier « vague » de `tools/demo.sh`. Rapport : [US-016-017-026-033-rapport-tests.md](../docs/rapports/tests/US-016-017-026-033-rapport-tests.md).

| AC | État | Preuve ou reste à faire |
|---|---|---|
| AC1 | Prouvé sur k3d ; mesure AWS en session 3 | 2 consommateurs prêts au relevé où KEDA franchit le seuil (pas de 7 s), 17 à 43 s après le début de la vague, 3 au plus. Le Contrôle absorbe la vague avec une file courte (7 au plus à 20/s, 13 à 40/s) : **`seuilFile` 5** (décision de Martin du 2026-12-07, valeur du chart), le seuil 20 n'aurait jamais été franchi |
| AC2 | Prouvé sur k3d | Retour à 1 après vidage de la file et 60 s de stabilisation (`refroidissementS`) |
| AC3 | Prouvé sur k3d | Vague et tir simultanés, p95 de la consultation 5 ms (k3d, sans valeur pour AWS) ; à mesurer sur AWS |
| AC4 | Prouvé sur k3d | Vendeurs de test créés juste avant la vague par l'API d'administration, jetons par le vrai flux code + PKCE, un vendeur par utilisateur virtuel, fichier dans `tools/.session/` (ignoré par git, refus d'un chemin du dépôt), vendeurs retirés en fin de tir |
| AC5 | Prouvé sur k3d | Identité `keda` : lecture de la longueur de file 200 ; publication refusée (`403 ACCESS_REFUSED`), lecture de messages, purge et définitions 401 |

## Session AWS 2 du 2026-12-09

Tir `2026-12-09T1632Z-aws` ([evenements.md](../docs/mesures/charge/2026-12-09T1632Z-aws/evenements.md)), vague de 30 soumissions/s pendant 2 min, 20 vendeurs de test.

| AC | Résultat sur EKS |
|---|---|
| AC1 | 2 consommateurs prêts au relevé où KEDA franchit le seuil (61 s après le début de la vague), 2 au plus (≤ 3) |
| AC2 | Retour à 1 consommateur 4 s après la fin du tir |
| AC3 | p95 de la consultation 7,4 ms pendant la vague (< 500 ms) ; vague : 7 186 requêtes, p95 105 ms, 0 % d'erreurs, code 0 |
| AC4 | Jetons des 20 vendeurs de test obtenus juste avant la vague (jeton admin renouvelé à chaque vendeur, [PR #74](https://github.com/QVL-Collector/collector/pull/74)) |
| AC5 | Non rejoué sur EKS (preuve k3d) |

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
| Validation Martin | 2026-12-14 |
| Livraison (PR / merge) | |

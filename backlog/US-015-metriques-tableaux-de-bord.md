# US-015 — Métriques et tableaux de bord de la plateforme

| Champ | Valeur |
|---|---|
| Epic | E4 Exploitation, charge et disponibilité |
| Statut | Livrée : AC1, AC2, AC4, AC5 et AC3 (`.ecartes`) prouvés sur AWS le 2026-12-09, alerte d'outbox prouvée par promtool (1 min 45, non provoquée sur EKS) ; validée par Martin le 2026-12-14 |
| Sprint | 2 (J5), reportée au sprint 3 (session AWS 3, [sprint-3.md](sprints/sprint-3.md)) |
| Engagement | Ferme |
| Estimation | 3 points |
| Dépend de | US-007, US-013 |
| Fonction(s) | DevOps, Back (instrumentation) |
| Service | Plateforme, Place de marché, Contrôle |
| Critères grille | C5, C6 |
| Exigences | ENF-14, ENF-15, ENF-25 |
| Branche | `feat/US-015-metriques-tableaux-de-bord` |

## Récit

En tant qu'exploitant, je veux voir en direct la latence, les erreurs, le nombre de pods et la longueur des files, afin de démontrer la montée en charge et de mesurer les indicateurs I2 et I3 à chaque sprint.

## Critères d'acceptation

### Fonctionnels

- **AC1** — Given les services instrumentés (OpenTelemetry dans `libs/platform`), When Prometheus les relève sur leur port de métriques distinct, Then le débit, la latence p95, le taux d'erreurs par route et la longueur des files sont disponibles.
- **AC2** — Given Grafana, When l'exploitant l'ouvre par `port-forward`, Then les tableaux de bord versionnés affichent latence p95, erreurs, réplicas HPA, longueur des files et nœuds.
- **AC3** — Given les règles d'alerte versionnées, When un message entre dans une file `.ecartes` ou que l'outbox n'est plus publiée, Then l'alerte est visible dans Grafana en moins de 2 minutes.
- **AC4** — Given un tir terminé, When l'export est lancé, Then les métriques de la fenêtre sont exportées en CSV dans `docs/mesures/charge/<date>/`.

### Non fonctionnels

- **AC5 (Sécurité)** — Given Grafana et Prometheus, When l'inventaire des points d'entrée est fait, Then ils sont en `ClusterIP`, absents de l'ALB ; le mot de passe Grafana est généré à chaque `up`, la connexion anonyme et l'inscription sont désactivées, et le couple `admin/prom-operator` est refusé.

## Avancement par AC

Au 2026-12-07. Back : PR #57 ouverte (métriques sur `:9091`). DevOps : branche `feat/US-014-015-observabilite-plateforme`, prouvée sur k3d avec les images de cette branche augmentées du code de la PR #57 ([rapport](../docs/rapports/tests/US-015-rapport-tests.md), section DevOps).

| AC | DevOps (k3d) | Reste sur AWS |
|---|---|---|
| AC1 | 4 services et broker relevés, 8 familles de séries présentes | Même contrôle sur EKS |
| AC2 | 3 tableaux versionnés chargés, Grafana par `port-forward` | Lecture pendant un tir |
| AC3 | `.ecartes` : alerte dans Grafana en 37 s ; outbox : 1 min 45 (promtool) | `--ecartes` sur EKS |
| AC4 | `tools/export-mesures.sh` : 12 CSV | Export après un vrai tir (D13) |
| AC5 | `ClusterIP`, `admin/prom-operator`, anonyme et inscription refusés, mot de passe tiré à chaque `up` | Inventaire de l'ALB (`controle-apres-deploiement.sh`) |

Session AWS 2 du 2026-12-09 ([observabilite-aws-2026-12-09.txt](../docs/mesures/US-014-015/observabilite-aws-2026-12-09.txt), [alerte-ecartes-aws-2026-12-09.txt](../docs/mesures/US-014-015/alerte-ecartes-aws-2026-12-09.txt)) :

| AC | Résultat sur AWS |
|---|---|
| AC1 | Port 9091 des 4 services et 15692 du broker relevés, 8 familles de séries présentes |
| AC2 | 3 tableaux versionnés chargés, Grafana interroge Prometheus |
| AC3 | `.ecartes` : `CanalMessageEcarte` active dans Grafana en 23 s (< 120 s), message de sonde retiré ensuite ; alerte d'outbox non provoquée sur EKS (promtool sur k3d) |
| AC4 | 12 CSV exportés après le tir : [`charge/2026-12-09T1632Z-aws/prometheus/`](../docs/mesures/charge/2026-12-09T1632Z-aws/prometheus/) |
| AC5 | Services `ClusterIP`, aucun Ingress ; `admin/prom-operator`, anonyme et inscription refusés (401) ; règles de l'ALB limitées à la liste blanche ([contrôle après déploiement](../docs/mesures/US-004/controle-20261209T1507Z.txt)) |

## Sécurité

| Exigence | Comment l'US la sert | AC |
|---|---|---|
| ES-07 | Outils d'observabilité non exposés | AC5 |
| ES-06 | Mot de passe généré par session | AC5 |
| ES-31 | Alerte sur messages écartés et outbox | AC3 |

Mesures : MO4, MO5.

## Tests attendus

| Type | Outil | Ce qui est prouvé | Fonction |
|---|---|---|---|
| Après déploiement | Requêtes Prometheus, inventaire, connexion Grafana refusée | AC1, AC2, AC5 | DevOps, Test |
| Résilience | Message invalide injecté | AC3 | Test |
| Contrôle manuel tracé | Export CSV après tir | AC4 | DevOps |

## Hors périmètre

- Notification externe des alertes : hors POC.

## Décisions liées

- [D09 — Observabilité](../docs/decisions/D09-observabilite.md) · [D12 — Indicateurs qualité](../docs/decisions/D12-indicateurs-qualite.md)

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
| Rapport de test | |
| Rapport de revue de code | |
| Validation Martin | 2026-12-14 |
| Livraison (PR / merge) | |

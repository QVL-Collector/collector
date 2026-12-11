# US-014 — Journaux centralisés et corrélés d'un bout à l'autre

| Champ | Valeur |
|---|---|
| Epic | E4 Exploitation, charge et disponibilité |
| Statut | Livrée : AC1, AC2, AC5, AC6 prouvés sur AWS le 2026-12-09, AC3 et AC4 dans CloudWatch le 2026-12-11 |
| Sprint | 1 (J4), reportée au sprint 3 (session AWS 3, [sprint-3.md](sprints/sprint-3.md)) |
| Engagement | Ferme (ordre de coupe S1 n° 2 : glisse en tête du sprint 2) |
| Estimation | 3 points |
| Dépend de | US-004, US-013 |
| Fonction(s) | DevOps (Fluent Bit, groupes de journaux), Back (`slog`, corrélation) |
| Service | Plateforme, Place de marché, Contrôle |
| Critères grille | C5, C6 |
| Exigences | ENF-25 |
| Branche | `feat/US-014-journaux-centralises` |

## Récit

En tant qu'exploitant, je veux retrouver dans CloudWatch tous les journaux d'une soumission, de la Place de marché au Contrôle, par un seul identifiant, afin de diagnostiquer un incident même après l'extinction du cluster.

## Critères d'acceptation

### Fonctionnels

- **AC1** — Given une soumission d'article, When elle est traitée, Then chaque journal JSON (`slog`) de la Place de marché et du Contrôle porte `service`, `correlation_id` et `trace_id`, l'identifiant de corrélation étant recopié dans chaque message du canal.
- **AC2** — Given Fluent Bit déployé en DaemonSet, When les services journalisent, Then les journaux arrivent dans le groupe applicatif (rétention 7 jours) et les événements `audit=true` dans le groupe d'audit (rétention 30 jours), tous deux dans la couche persistante.
- **AC3** — Given un incident provoqué (Contrôle arrêté pendant une soumission), When l'exploitant cherche l'identifiant de corrélation dans CloudWatch, Then il reconstitue le parcours et identifie la cause.
- **AC4** — Given une décision de contrôle appliquée, When elle est journalisée, Then un événement d'audit horodaté indique l'article, la révision et l'issue.

### Non fonctionnels

- **AC5 (Sécurité)** — Given un jeton, une URL présignée ou un secret dans une requête, When il est journalisé, Then il est masqué à la source puis dans Fluent Bit ; une valeur piégée est absente de CloudWatch.
- **AC6 (Sécurité)** — Given un événement d'audit émis par un service, When il est rangé, Then son origine vient des métadonnées Kubernetes, pas du contenu du message.

## Avancement par AC

Au 2026-12-07. Back : PR #56 fusionnée ([rapport](../docs/rapports/tests/US-014-rapport-tests.md), section Back). DevOps : branche `feat/US-014-015-observabilite-plateforme`, prouvée sur k3d (section DevOps du rapport).

| AC | Back | DevOps (k3d) | Reste sur AWS |
|---|---|---|---|
| AC1 | Prouvé | Journaux corrélés relus après collecte | — |
| AC2 | — | Aiguillage app/audit prouvé (sortie standard) ; groupes et rétentions déjà en IaC | Arrivée dans CloudWatch, rétentions : `controle-observabilite.sh --valeurs aws` |
| AC3 | Corrélation de bout en bout prouvée en test | Commande `--correlation` et requête enregistrée prêtes | Incident provoqué (Contrôle arrêté), parcours dans Logs Insights |
| AC4 | Prouvé | — | Visible dans `/collector/audit` |
| AC5 | Source prouvée | Seconde couche prouvée (6 valeurs piégées) | Valeurs piégées absentes de CloudWatch |
| AC6 | Côté service prouvé | Origine par les métadonnées prouvée | Flux CloudWatch `namespace.pod` |

Session AWS 2 du 2026-12-09 : `controle-observabilite.sh --valeurs aws` tout vert ([observabilite-aws-2026-12-09.txt](../docs/mesures/US-014-015/observabilite-aws-2026-12-09.txt)).

| AC | Résultat sur AWS |
|---|---|
| AC2 | Journaux dans CloudWatch par le rôle du nœud ; `audit=true` dans `/collector/audit`, le reste dans `/collector/app` ; rétentions 7 et 30 jours |
| AC3 | **Non joué** : incident provoqué (Contrôle arrêté) et parcours par `--correlation` à faire |
| AC4 | Aiguillage d'un événement d'audit de sonde prouvé ; événement d'une vraie décision dans `/collector/audit` non relevé |
| AC5 | 9 valeurs piégées absentes de CloudWatch, masquées par Fluent Bit |
| AC6 | Événement déclaré `service=transactions` rangé sous `controle.sonde-journaux` (métadonnées Kubernetes) |

Analyse Trivy du contrôle après déploiement : `fluent-bit` 5.2.1 rouge pour CVE-2026-136270 et CVE-2026-140044 (exceptions en attente de Martin, voir [US-004](US-004-environnement-aws-https.md)).

Session AWS 3 du 2026-12-11 : [incident-correlation-2026-12-11T135648Z.txt](../docs/mesures/US-014-015/incident-correlation-2026-12-11T135648Z.txt). Premier passage ([incident-correlation-2026-12-11.txt](../docs/mesures/US-014-015/incident-correlation-2026-12-11.txt)) interrompu par un brouillon refusé (400) ; second passage vert avec un corps de requête en ASCII.

| AC | Résultat sur AWS |
|---|---|
| AC3 | Contrôle arrêté (KEDA en pause à 0 réplica) ; article soumis pendant l'arrêt (202), resté `en_controle` 150 s ; reprise après 165 s d'arrêt, article `refuse`. CloudWatch Logs Insights sur `/collector/app` et `/collector/audit`, par l'identifiant de corrélation `bfdc0d0c-…` : 8 événements de la Place de marché, du Contrôle et d'Interactions ; cause identifiée : `controle.demande_relancee` (« contrôle sans résultat après le délai, demande réémise ») pendant l'arrêt, résultat seulement après la reprise |
| AC4 | Événement d'audit horodaté `controle.resultat_applique` dans `/collector/audit` : article, révision, issue `refuse` ; origine `place-de-marche/<pod>` lue dans les métadonnées Kubernetes |

Contrôle après déploiement du 2026-12-11 : `fluent-bit` 5.2.1 vert après les exceptions de la [PR #97](https://github.com/QVL-Collector/collector/pull/97) (voir [US-004](US-004-environnement-aws-https.md)). Tous les AC sont prouvés.

## Sécurité

| Exigence | Comment l'US la sert | AC |
|---|---|---|
| ES-23 | Journal d'audit hors du cluster, survivant à l'extinction | AC2, AC4, AC6 |
| ES-06 | Aucun secret en journal | AC5 |

Mesures : MS8, MO1 à MO3, MO7.

## Tests attendus

| Type | Outil | Ce qui est prouvé | Fonction |
|---|---|---|---|
| Unitaire back | `go test` (masquage, propagation) | AC1, AC5 | Back |
| Après déploiement | Requête CloudWatch Logs Insights sur un identifiant | AC2, AC3, AC4, AC6 | DevOps, Test |
| Sécurité négative | Valeur piégée recherchée dans CloudWatch | AC5 | Test |

## Hors périmètre

- Métriques, Prometheus et Grafana : US-015.

## Décisions liées

- [D09 — Observabilité](../docs/decisions/D09-observabilite.md)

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
| Rapport de test | [US-014-rapport-tests.md](../docs/rapports/tests/US-014-rapport-tests.md) |
| Rapport de revue de code | [US-014-revue-code.md](../docs/rapports/revues/US-014-revue-code.md), [US-014-015-devops-revue-code.md](../docs/rapports/revues/US-014-015-devops-revue-code.md) |
| Validation Martin | AAAA-MM-JJ |
| Livraison (PR / merge) | |

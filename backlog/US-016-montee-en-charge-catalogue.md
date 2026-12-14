# US-016 — Absorber un pic de visiteurs sur le catalogue

| Champ | Valeur |
|---|---|
| Epic | E4 Exploitation, charge et disponibilité |
| Statut | En cours : AC2 à AC6 prouvés sur EKS le 2026-12-09, AC1 depuis le poste le 2026-12-11 ; AC7 relu et tracé le 2026-12-14 (0 constat sur 82 fichiers), validation finale de Martin à confirmer |
| Sprint | 2 (J5), reportée au sprint 3 (session AWS 3, [sprint-3.md](sprints/sprint-3.md)) |
| Engagement | Ferme |
| Estimation | 5 points |
| Dépend de | US-010, US-015 |
| Fonction(s) | DevOps (HPA, tir, `demo.sh`), Test (scénario) |
| Service | Place de marché, Plateforme |
| Critères grille | C5, C10, C6 |
| Exigences | ENF-14, ENF-15, ENF-16 |
| Branche | `feat/US-016-montee-en-charge-catalogue` |

## Récit

En tant que direction de Collector, je veux que le catalogue reste rapide quand les visiteurs affluent après un salon ou une campagne, puis que les ressources reviennent au minimum, afin de vendre plus sans payer une capacité inutile.

## Critères d'acceptation

### Fonctionnels

- **AC1** — Given les seuils écrits dans `tests/charge/` avant le premier tir (p95 < 500 ms, erreurs < 1 %, contrôles de contenu ≥ 99 %), When le scénario k6 progressif est lancé depuis le poste à travers l'ALB sur la consultation du catalogue, Then k6 se termine avec un code de sortie nul.
- **AC2** — Given la Place de marché à 2 réplicas au repos, When la CPU dépasse le seuil du HPA pendant le tir, Then un nouveau pod est prêt en 90 secondes au plus et le nombre de réplicas monte jusqu'à 6 au plus.
- **AC3** — Given la fin du tir, When 10 minutes se sont écoulées, Then le nombre de réplicas est revenu à 2.
- **AC4** — Given des pods en attente faute de place, When le Cluster Autoscaler est retenu par XP01 (X9), Then un nœud est prêt en 5 minutes au plus, 4 nœuds au plus, et il est retiré après le tir.
- **AC5** — Given un environnement allumé et `tools/status.sh` vert, When `tools/demo.sh` est lancé, Then il affiche pods, nœuds, latence et erreurs, puis enchaîne les paliers nominal, montée et descente.
- **AC6** — Given chaque tir, When il se termine, Then le rapport HTML k6 et l'export des métriques sont archivés dans `docs/mesures/charge/<date>/`.

### Non fonctionnels

- **AC7 (Sécurité)** — Given un rapport de tir à publier, When il est relu avant commit, Then il ne contient ni jeton, ni adresse IP de Martin, ni paramètre de connexion.

## Sécurité

| Exigence | Comment l'US la sert | AC |
|---|---|---|
| ES-29 | Plafonds de mise à l'échelle, charge maîtrisée | AC2, AC4 |

Mesures : MS10, MT7, MT8.

## Tests attendus

| Type | Outil | Ce qui est prouvé | Fonction |
|---|---|---|---|
| Charge | k6, Prometheus, Grafana | AC1 à AC4, AC6 | DevOps (tir), Test (scénario) |
| Contrôle manuel tracé | Relecture MT7 | AC7 | Test |
| Charge (profil court, non bloquant) | k6 sur `main` | AC1 | DevOps |

## Hors périmètre

- Perte d'une instance pendant le tir : US-017.
- Vague de soumissions et KEDA : US-026.

## Décisions liées

- [D03 — Hébergement et orchestration](../docs/decisions/D03-hebergement-orchestration.md) (X7, X9) · [D13 — Stratégie de tests et de charge](../docs/decisions/D13-strategie-tests-charge.md) · [D11](../docs/decisions/D11-iac-allumage-cout.md) (`demo.sh`)

## Avancement (préparation hors ligne du 2026-12-07)

Livrables : HPA de la Place de marché et du front (déjà en place, cible CPU 70 %, 2 à 6, descente 60 s sur AWS), répartition et budget d'interruption (chart `infra/application`), `tests/charge/catalogue.js` (seuils), `tools/demo.sh` (paliers, suivi, bilan, archive). Rapport : [US-016-017-026-033-rapport-tests.md](../docs/rapports/tests/US-016-017-026-033-rapport-tests.md).

| AC | État | Preuve ou reste à faire |
|---|---|---|
| AC1 | Prêt, vert sur k3d | Seuils `p(95)<500`, erreurs `<1 %`, contrôles `≥99 %` écrits dans `tests/charge/catalogue.js` avant tout tir ; k3d : code de sortie 0 aux quatre tirs. AWS : `demo.sh --source poste` par l'ALB (lettre de l'AC) |
| AC2 | Mécanisme prouvé sur k3d | 2 → 4 réplicas (plafond local), nouveau pod prêt 0 à 9 s après le seuil (4 tirs). Le bilan de `demo.sh` mesure désormais le délai depuis le premier relevé où la CPU atteint la cible du HPA (lettre de l'AC). AWS : ≤ 90 s et ≤ 6 à mesurer ; capacité : 3 nœuds t3.medium (décision de Martin du 2026-12-07) |
| AC3 | Mécanisme prouvé sur k3d | Retour à 2 réplicas 32 à 70 s après le tir (descente 60 s, valeur AWS). À mesurer sur EKS |
| AC4 | Outillé ; **à prouver en session AWS 3** | Cluster Autoscaler retenu (décision de Martin du 2026-12-07, [D03](../docs/decisions/D03-hebergement-orchestration.md) complément) : installé par `tools/up-flux.sh` (namespace `autoscaler`, chart 9.61.0, image 1.35.3 épinglée), `LabRole` du nœud par l'IMDS (exception de `tools/sortie-sans-imds.jq`), node group 3 → 4 découvert par ses étiquettes (Terraform). Scénario `tools/demo.sh --autoscaler` : lest de pods en attente, délai jusqu'au nœud prêt (≤ 300 s), retour à 3. Non testable sur k3d : rendu Helm, admission PSA `restricted` (dry-run serveur) et filtre IMDS prouvés. Repli si échec : node group fixe de 3 nœuds |
| AC5 | Prouvé sur k3d | `tools/demo.sh` : nœuds, pods, CPU, consommateurs et files toutes les 5 s, tableau de bord k6 (latence, erreurs) sur `127.0.0.1:5665`, paliers nominal, montée, pic, descente. AWS : `tools/status.sh` vert avant |
| AC6 | Prouvé sur k3d | `docs/mesures/charge/<date>-<profil>/` : rapport HTML k6, résumés JSON, `suivi.csv`, `evenements.md` avec bilan par AC |
| AC7 | Outillé, relecture manuelle restante | Adresses masquées à l'écriture (`masquer_ip`), alerte si une adresse reste dans le HTML ; aucun jeton ni identifiant dans les sorties (vérifié sur les archives k3d) |

## Session AWS 2 du 2026-12-09

Tir `2026-12-09T1632Z-aws` ([evenements.md](../docs/mesures/charge/2026-12-09T1632Z-aws/evenements.md), profil `aws`, Job k6 dans le cluster, perte d'un pod, vague) et scénario Cluster Autoscaler ([autoscaler](../docs/mesures/charge/2026-12-09T1646Z-aws-autoscaler/evenements.md)).

| AC | Résultat sur EKS |
|---|---|
| AC1 | Seuils respectés, code 0 : 89 808 requêtes, p95 7,4 ms, 0 % d'erreurs. Tir lancé **dans le cluster** (`source cluster`) : la lettre de l'AC (depuis le poste à travers l'ALB, `--source poste`) reste à jouer |
| AC2 | Nouveau pod prêt 21 s après le passage de la CPU au-dessus de 70 % (≤ 90 s), 6 réplicas au plus |
| AC3 | Retour à 2 réplicas 61 s après le tir (≤ 10 min) |
| AC4 | Nœud supplémentaire prêt 59 s après le premier pod en attente (≤ 300 s), 4 nœuds au plus ; retour à 3 nœuds 251 s après le retrait du lest. `LabRole` par l'IMDS suffit au Cluster Autoscaler : risque R7 levé |
| AC5 | `demo.sh` : suivi des pods, nœuds, CPU et files, paliers enchaînés, bilan |
| AC6 | Rapport HTML k6, résumés JSON, `suivi.csv`, `evenements.md` et 12 CSV Prometheus archivés |
| AC7 | Adresses masquées (`<ip>`) dans les archives ; relecture MT7 de Martin à tracer |

## Session AWS 3 du 2026-12-11

Tir `2026-12-11T1400Z-aws` depuis le poste à travers l'ALB ([evenements.md](../docs/mesures/charge/2026-12-11T1400Z-aws/evenements.md), [tir-poste-2026-12-11.txt](../docs/mesures/US-016/tir-poste-2026-12-11.txt)), avec vague de soumissions et perte d'un pod.

| AC | Résultat sur EKS |
|---|---|
| AC1 | k6 lancé depuis le poste sur `https://collector.qvl-project.com`, code de sortie 0, seuils respectés : 89 707 requêtes, 203,6 req/s en moyenne, p95 101,3 ms, médiane 91,5 ms, 0 % d'erreurs, contrôles 100 % |
| AC2 | Nouveau pod prêt au relevé où la CPU dépasse la cible (0 s, ≤ 90 s) ; 6 réplicas au plus |
| AC3 | Retour à 2 réplicas 103 s après le tir (≤ 10 min) |
| AC6 | Rapport HTML k6, résumés JSON, `suivi.csv`, `evenements.md` et 12 CSV Prometheus archivés |
| AC7 | Adresses du poste et IP privées des exports Prometheus masquées dans les archives ([PR #107](https://github.com/QVL-Collector/collector/pull/107)) ; relecture MT7 de Martin à tracer |

## Relecture MT7 du 2026-12-14 (AC7)

Contrôle manuel tracé, relu par l'automate ; **validation finale de Martin à confirmer**. Preuve : [relecture-mt7-2026-12-14.txt](../docs/mesures/US-016/relecture-mt7-2026-12-14.txt).

| Contrôle | Résultat |
|---|---|
| `bash tools/relire-rapports.sh docs/mesures/charge docs/mesures/US-016` (jetons JWT et `Bearer`, en-tête `Authorization`, clés et paramètres présignés AWS, URL avec identifiants, mots de passe et secrets, IPv4 hors plages privées et hors masques), y compris le bloc de données compressé (gzip, base64) des rapports HTML k6, qu'un `grep` direct ne lit pas | 82 fichiers, **0 constat** |
| Masques présents | `<ip>` : 15 (adresse du poste) ; `<ip-privee>` : 1 479 (nœuds et pods des CSV Prometheus) ; aucune IPv4 en clair |
| Noms d'hôtes AWS (ALB, RDS), variables AWS, kubeconfig | Aucun |
| Données des 9 rapports HTML décodées | Aucune URL ; seul `scriptPath` du tir depuis le poste (2026-12-11T1400Z) montre le chemin du dépôt sur le poste, sans nom d'utilisateur ni secret : pas une fuite |

Verdict : aucun jeton, aucune adresse IP de Martin, aucun paramètre de connexion dans les rapports publiés ; rien à masquer. Outil réutilisable avant chaque commit de tir : `tools/relire-rapports.sh` (cas testés en CI par `tools/tests/relire-rapports.sh`).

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
| Rapport de revue de code | [US-016-017-026-033-revue-code.md](../docs/rapports/revues/US-016-017-026-033-revue-code.md) (fusion après correction ; retours traités le 2026-12-07) |
| Validation Martin | AAAA-MM-JJ |
| Livraison (PR / merge) | |

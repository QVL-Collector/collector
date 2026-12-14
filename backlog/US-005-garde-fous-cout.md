# US-005 — Garde-fous de coût : destruction programmée et journal des coûts

| Champ | Valeur |
|---|---|
| Epic | E2 Plateforme AWS |
| Statut | Livrée : AC1 à AC8 prouvés sur AWS (sessions du 2026-12-09, du 2026-12-11 et du 2026-12-14) ; validation finale de Martin à la démonstration |
| Sprint | 1 (J4), reportée au sprint 3 (session AWS 2, [sprint-3.md](sprints/sprint-3.md)) |
| Engagement | Ferme |
| Estimation | 2 points |
| Dépend de | US-004 |
| Fonction(s) | DevOps |
| Service | Plateforme |
| Critères grille | C5 |
| Exigences | ENF-16, ENF-28 |
| Branche | `feat/US-005-garde-fous-cout` |

## Récit

En tant que Lead Developer, je veux que l'environnement se détruise de lui-même avant la fin de la session et que chaque session laisse une trace de son coût, afin qu'un oubli ne consomme pas le budget de 50 $ et que le POC reste démontrable jusqu'à la soutenance.

## Critères d'acceptation

### Fonctionnels

- **AC1** — Given un `up` dont l'`apply` a réussi, When le script se poursuit, Then la destruction programmée est armée immédiatement, même si la suite échoue : node group, RDS, ALB et NAT 30 minutes avant la fin de session ; cluster et adresse 10 minutes avant (G1).
- **AC2** — Given une destruction programmée armée, When la fin de session approche sans `down`, Then les ressources facturables sont réellement supprimées avant l'expiration des identifiants (X15), et l'inventaire strict suivant le confirme.
- **AC3** — Given un nouveau « Start Lab » pendant une session, When `tools/up.sh --prolonger` s'exécute, Then les planifications sont repoussées.
- **AC4** — Given un `down` réussi, When il se termine, Then les planifications restantes sont supprimées.
- **AC5** — Given chaque session, When `down` se termine, Then une ligne (date, durée allumée, coût estimé) est ajoutée à `docs/mesures/couts.csv` et le cumul du projet est affiché.
- **AC6** — Given un cumul estimé supérieur ou égal à 70 % du budget réel (35 $), When `tools/up.sh` s'exécute sans l'option explicite de répétition de soutenance, Then il refuse de démarrer (G5).
- **AC7** — Given un `up` réussi, When il se termine, Then un rappel est programmé sur le poste 45 minutes avant la fin de session (G7).

### Non fonctionnels

- **AC8 (Sécurité)** — Given le journal des coûts, When il est relu avant commit, Then il ne contient ni identifiant de compte, ni adresse IP, ni identifiant de session.

## Sécurité

| Exigence | Comment l'US la sert | AC |
|---|---|---|
| ES-29 | Alerte de coût couverte par le journal et le seuil d'arrêt (G5) | AC5, AC6 |

Mesures : MS10, MI5.

## Tests attendus

| Type | Outil | Ce qui est prouvé | Fonction |
|---|---|---|---|
| Après déploiement | Inventaire strict après déclenchement de G1 sur une session courte | AC1, AC2, AC4 | DevOps |
| Unitaire (script) | Jeu de journaux fictifs pour le calcul du cumul et du seuil | AC5, AC6 | DevOps |
| Contrôle manuel tracé | Relecture du journal avant commit | AC8 | Test |

## Hors périmètre

- Alerte AWS Budgets (G6) : seulement si la sonde XP00 l'a montrée créable.

## Décisions liées

- [D11 — IaC, allumage et extinction, garde-fou coût](../docs/decisions/D11-iac-allumage-cout.md) (G1, G5, G7 ; X15)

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
| Validation Martin | AAAA-MM-JJ |
| Livraison (PR / merge) | |

### Avancement au 2026-11-20 (sans action AWS)

Une grande partie venait d'US-004 (`up.sh`, `down.sh`, `lib.sh`). Écart AC par AC et compléments sur la branche :

| AC | Déjà couvert | Complété |
|---|---|---|
| AC1 | Armement juste après l'`apply`, même en échec (`set +e` autour de l'`apply`) | Piège `EXIT` (Ctrl-C, `TERM`, terminal fermé) qui arme sur ce qui a été créé ; cibles lues dans l'état (`terraform show -json`) et non plus dans les sorties, absentes après un `apply` partiel ; refus si T-30 est à moins de 2 min |
| AC2 | Six planifications (node group, RDS, ALB, NAT à T-30 ; cluster, adresse à T-10), champs en casse Scheduler (session 1 d'XP01) | Cibles par adresse Terraform exacte (MI5) ; clé KMS, bucket et reste de la couche persistante jamais ciblés (testé) ; ressources restantes non facturables listées dans `tools/README.md` |
| AC3 | `up.sh --prolonger` réarme G1 sur la nouvelle fin | Rappel G7 reprogrammé aussi |
| AC4 | `down.sh` supprimait le groupe sans vérifier | `supprimer_planifications` : suppression puis attente de la disparition du groupe (évite un groupe « DELETING » qui ferait échouer l'inventaire strict) ; rappel du poste annulé une fois l'extinction réussie |
| AC5 | Ligne `date;duree_allumee_min;cout_estime_usd` et cumul affiché par `down.sh` | Écriture factorisée (`ajouter_cout`), ajout sûr après une dernière ligne sans fin de ligne |
| AC6 | Refus à 70 % sauf `--repetition-soutenance` | Contrôle déplacé avant tout appel AWS ; décision factorisée (`autoriser_allumage_g5`) et testée (34,99 $ autorisé, 35,00 $ refusé, répétition autorisée, CRLF) |
| AC7 | Rappel seulement affiché dans le terminal | Rappel programmé 45 min avant la fin, sans privilège : tâche planifiée de l'utilisateur sous Windows (boîte de dialogue), `at` + `notify-send` ou `wall` sous Linux ; armé avec G1, donc même si la suite du `up` échoue |
| AC8 | Format sans compte, adresse ni session | Relecture automatisée du `couts.csv` du dépôt dans le test |

Vérifications hors AWS : `bash -n` ; `shellcheck --severity=warning` (image épinglée de `tools/ci/outils.yml`) vert sur `tools/*.sh` et `tools/tests/*.sh` ; `actionlint` vert ; `bash tools/tests/garde-fous-cout.sh` (86 cas après la revue de code, dont l'armement et le piège de sortie avec Scheduler et Terraform simulés) et `bash tools/tests/sortie-sans-imds.sh` verts, désormais joués en CI (job « Workflows et scripts ») ; script PowerShell du rappel analysé sans erreur par le parseur PowerShell (sans enregistrement de tâche).

Reste à prouver en session AWS (X15) :

- **AC1, AC2** : session courte avec `--fin-lab` proche (≈ 80 min), sans `down` : planifications créées sous `LabRole` (`iam:PassRole` vers Scheduler), exécution à T-30 puis T-10, puis `status.sh --strict` (ressources facturables parties ; reste VPC, groupes de sécurité, journaux) ; vérifier la casse acceptée par Scheduler (`DbInstanceIdentifier`, `elasticloadbalancingv2`) et que le cluster se supprime bien après le node group (sinon avancer T-30 de 5 min, D11). Un `down.sh` termine la session avant « End Lab ».
- **AC1 (interruption)** : Ctrl-C pendant l'`apply` : le piège arme les planifications sur les ressources déjà créées.
- **AC3** : `up.sh --prolonger --fin-lab HH:MM` après un nouveau « Start Lab » : `aws scheduler list-schedules --group-name collector` montre les nouvelles échéances.
- **AC4** : après `down.sh`, aucune planification ni groupe (`inventaire.sh --strict`) et tâche `Collector-rappel-fin-lab` absente.
- **AC7** : tâche planifiée créée sans élévation sur le poste et boîte de dialogue affichée à l'heure (`Get-ScheduledTask Collector-rappel-fin-lab`).
- **AC5, AC8** : ligne réelle ajoutée au `down.sh`, relue avant commit (contrôle manuel tracé).

### Session AWS 2 du 2026-12-09 (session `20261209T1507Z`)

Preuves : [armement-2026-12-09.txt](../docs/mesures/US-005/armement-2026-12-09.txt), [sessions.csv](../docs/mesures/sessions.csv), [couts.csv](../docs/mesures/couts.csv).

| AC | Résultat |
|---|---|
| AC1 | 6 planifications G1 `ENABLED` sous `LabRole` : node group, RDS, ALB, NAT à T-30 ; cluster EKS et adresse à T-10 (casse Scheduler acceptée) |
| AC2 | **Non prouvé** : la session s'est terminée par `down.sh` avant T-30, G1 ne s'est pas déclenché |
| AC3 | **Non joué** (`up.sh --prolonger`) |
| AC4 | Après `down.sh` : planifications supprimées, inventaire strict vide |
| AC5 | Ligne `2026-12-09;125;0.79` ajoutée par `down.sh` ; cumul ≈ 1,12 $ sur 50 $ |
| AC7 | Tâche `Collector-rappel-fin-lab` créée sans élévation, prête, échéance 45 min avant la fin du lab ; boîte de dialogue non constatée (tâche annulée par `down.sh` avant l'échéance) |
| AC8 | `couts.csv` sans compte, adresse ni session (relecture à confirmer par Martin, contrôle manuel tracé) |

`down.sh` : 14 min (cible 20), destroy statut 0.

Reste : AC2 (session courte sans `down`, déclenchement réel de G1 puis inventaire strict), AC3 (`--prolonger` après un nouveau « Start Lab »).

### Session AWS 3 du 2026-12-11 (session `20261211T1309Z`), relevée le 2026-12-14

Preuves : [g1-declenchement-2026-12-11.txt](../docs/mesures/US-005/g1-declenchement-2026-12-11.txt), [sessions.csv](../docs/mesures/sessions.csv), [couts.csv](../docs/mesures/couts.csv).

| AC | Résultat |
|---|---|
| AC2 | **Prouvé** : aucun `down.sh` avant la fin du lab ; G1 a supprimé cluster, node group, RDS, ALB, NAT et adresse. L'inventaire strict de la session suivante, avant tout `down.sh`, ne liste plus que des ressources non facturables (groupes cibles, VPC, groupes de sécurité, groupe Scheduler, deux enregistrements A), comme prévu par le protocole |
| AC4 | `down.sh` du 2026-12-14 : groupe Scheduler supprimé, inventaire strict vide hors couche persistante |
| AC5 | Ligne écrite par `down.sh` fausse (4063 min, la durée court depuis le début de la session sans tenir compte de G1) ; corrigée à la main en `2026-12-11;227;1.44`, cumul ≈ 2,56 $ sur 50 $ |

Écarts (dette J7), **corrigés** par la [PR #113](https://github.com/QVL-Collector/collector/pull/113) (bornage à T-10 et date de la session par `periode_cout`, suppression des groupes `eks-cluster-sg-collector-*` sans cluster avant le destroy, tests hors ligne dans `tools/tests/garde-fous-cout.sh`) : `down.sh` devait borner la durée allumée à l'heure de G1 quand G1 s'est déclenché, et supprimer le groupe de sécurité `eks-cluster-sg-collector-*` laissé par EKS, qui bloque le destroy du VPC après une suppression du cluster par G1 (supprimé à la main le 2026-12-14).

Reste : AC3 (`--prolonger`), prouvé le 2026-12-14 ci-dessous.

### Session AWS 4 du 2026-12-14 (session `20261214T0900Z`)

Preuves : [prolonger-2026-12-14.txt](../docs/mesures/US-005/prolonger-2026-12-14.txt), [sessions.csv](../docs/mesures/sessions.csv), [couts.csv](../docs/mesures/couts.csv).

| AC | Résultat |
|---|---|
| AC3 | **Prouvé** : `up.sh --fin-lab 12:00` puis `up.sh --prolonger --fin-lab 13:16` (nouveau « Start Lab » simulé en avançant la première fin) ; les 6 planifications passent de 10:30Z/10:50Z à 11:46Z/12:06Z, toujours `ENABLED`, et le rappel G7 de 11:15 à 12:31 |
| AC4 | `down.sh` (version corrigée par la PR #113) : planifications et groupe supprimés, tâche `Collector-rappel-fin-lab` absente, inventaire strict vide ; 18 min (cible 20) |
| AC5 | Ligne `2026-12-14;85;0.54` écrite par `down.sh` corrigé ; cumul ≈ 3,10 $ sur 50 $ |
| AC7 | **Affichage constaté** : tâche programmée déclenchée à la main à 11:02 (même action), résultat 267009 (boîte ouverte) puis 0 (fermée par OK) ; l'échéance programmée (45 min avant la fin) est prouvée depuis le 2026-12-09 |
| AC8 | `couts.csv` relu le 2026-12-14 : ni identifiant de compte, ni adresse IP, ni identifiant de session (contrôle automatisé du test + relecture tracée) ; validation finale de Martin à la démonstration |

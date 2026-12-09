# US-006 — Cloisonnement du cluster : politiques réseau, admission, IMDS

| Champ | Valeur |
|---|---|
| Epic | E2 Plateforme AWS |
| Statut | En cours : AC1 à AC7 prouvés sur EKS le 2026-12-09 (163 ok, 0 ko) ; reste la validation de Martin |
| Sprint | 1 (J4), reportée au sprint 3 (session AWS 2, [sprint-3.md](sprints/sprint-3.md)) |
| Engagement | Ferme |
| Estimation | 5 points |
| Dépend de | US-004 |
| Fonction(s) | DevOps |
| Service | Plateforme |
| Critères grille | C8, C2 |
| Exigences | ENF-03 |
| Branche | `feat/US-006-cloisonnement-cluster` |

## Récit

En tant que responsable de la sécurité de la plateforme, je veux que chaque pod ne puisse joindre que ce dont il a besoin et qu'aucun manifest dangereux ne soit admis, afin qu'un service compromis ne puisse ni atteindre les autres, ni obtenir les identifiants AWS du nœud.

## Critères d'acceptation

### Fonctionnels

- **AC1** — Given chaque namespace applicatif, When le chart est installé, Then une politique réseau refuse par défaut l'entrée et la sortie, et seuls les flux listés dans le chart sont ouverts (DNS, base pour les services qui en ont une, broker, Keycloak, ALB vers les NodePorts).
- **AC2** — Given les namespaces applicatifs, When un pod privilégié, en `hostNetwork` ou avec `hostPath` est soumis, Then il est refusé (PSS « restricted », X18).
- **AC3** — Given la politique d'admission, When un Service `LoadBalancer` ou un NodePort hors liste est soumis, Then il est refusé.
- **AC4** — Given les quotas posés par namespace, When un Deployment dépasse les plafonds (HPA 6, KEDA 3), Then la création est refusée.

### Non fonctionnels

- **AC5 (Sécurité, X16)** — Given un pod non autorisé, When il demande un jeton IMDSv2 puis les identifiants du rôle du nœud, Then la demande est refusée ; une requête IMDSv1 est refusée depuis tout pod ; les seuls pods autorisés (Place de marché pour S3, Fluent Bit, Cluster Autoscaler) obtiennent l'accès.
- **AC6 (Sécurité, X12, X19)** — Given un pod quelconque, When il tente de joindre la base, le broker ou la console de Keycloak sans flux autorisé, Then la connexion est refusée ; chaque refus est accompagné du test réussi du flux autorisé correspondant.
- **AC7 (Sécurité)** — Given un pod d'un namespace applicatif, When il tente de lire les Secrets d'un autre namespace, Then l'accès est refusé.

## Sécurité

| Exigence | Comment l'US la sert | AC |
|---|---|---|
| ES-38 | Cloisonnement réseau entre services, accès AWS réservé | AC1, AC5, AC6, AC7 |
| ES-07 | Aucune exposition par Service `LoadBalancer` ou NodePort hors liste | AC3 |

Mesures : MS3, MS4, MS5, MC3, MA8. Écart V1 assumé : identité d'exécution unique `LabRole` ([architecture-technique.md](../docs/architecture/architecture-technique.md) § 9.8).

## Tests attendus

| Type | Outil | Ce qui est prouvé | Fonction |
|---|---|---|---|
| Après déploiement | Pods de test (refus et flux autorisés), `kubectl auth can-i` | AC1, AC5, AC6, AC7 | DevOps, Test |
| Sécurité négative | Manifests non conformes soumis à l'admission | AC2, AC3, AC4 | Test |
| Configuration en code | Trivy `config` sur le chart rendu | AC1 à AC4 | DevOps |

## Hors périmètre

- Droits par sujet sur le broker : US-011.
- Politique « réserver » limitée à Transactions : US-030.

## Décisions liées

- [D03 — Hébergement et orchestration](../docs/decisions/D03-hebergement-orchestration.md) (MS3 à MS5 ; X12, X16, X18, X19)
- [D14 — Expérimentations](../docs/decisions/D14-experimentations.md) (critères bloquants rejoués sur l'IaC du POC)

## Avancement au 2026-12-07 (hors ligne, sans action AWS)

Livré sur la branche, prouvé sur un cluster k3d dédié (k3s 1.35.5, politiques réseau appliquées par kube-router) par `tools/k3d-cloisonnement.sh`, puis `tools/controle-cloisonnement.sh`, même script sur EKS ([rapport de test](../docs/rapports/tests/US-006-rapport-tests.md)) :

- `infra/k8s/application.yaml` : étiquettes `collector/cloisonnement: actif` et `collector/plafond-repliques` sur les namespaces applicatifs, compte `default` sans jeton monté, quota `plafonds` et `LimitRange` `defauts` par namespace ; refus par défaut, DNS et PSS `restricted` déjà posés par US-007.
- `infra/k8s/admission.yaml` (nouveau) : trois `ValidatingAdmissionPolicy` natives (MS5) ; liste des NodePorts dans `kube-system` (`infra/k8s/nodeports-autorises.yaml`, créée si absente), hors de portée du compte `deployeur`, réécrite par `up-flux.sh` depuis Terraform.
- `infra/k8s/socle.yaml` : namespace `default` limité au DNS et à Internet hors plages privées (un pod quelconque ne joint plus RDS ni le broker sur EKS).
- `tools/up-flux.sh` : pose de l'admission et de la liste des NodePorts avant les Secrets et le chart.

| AC | Preuve | Statut |
|---|---|---|
| AC1 | Refus par défaut en entrée et en sortie dans les 7 namespaces, politiques des charts présentes, DNS ouvert et refusé là où il n'est pas déclaré ; rendu AWS du chart admis | Prouvé sur k3d ; ALB vers NodePorts à rejouer sur EKS |
| AC2 | Pods privilégié, `hostNetwork`, `hostPath` refusés dans les 7 namespaces, pod conforme admis ; aucun pod du chart refusé | Prouvé sur k3d ; rejeu EKS |
| AC3 | `LoadBalancer` refusé (7 namespaces et `default`), NodePort sans port, hors liste ou déplacé refusé, NodePorts du chart admis | Prouvé sur k3d ; rejeu EKS avec les NodePorts de Terraform |
| AC4 | Deployment, mise à l'échelle, HPA et ScaledObject au-delà du plafond refusés, plafond admis ; quotas posés | Prouvé sur k3d (ScaledObject avec une CRD minimale) ; rejeu EKS avec KEDA (US-026) |
| AC5 | Union des politiques sans IMDS dans chaque namespace (k3d) ; jeton IMDSv2 refusé au Contrôle, à la Place de marché sans étiquette et à `default`, IMDSv1 en 401, identifiants obtenus par la seule Place de marché | **À prouver en session AWS 2** ; Fluent Bit et Cluster Autoscaler à leur installation |
| AC6 | 32 flux : chaque refus (base, broker et sa console, Keycloak et sa gestion, « réserver », Internet) accompagné du flux autorisé correspondant | Prouvé sur k3d ; rejeu EKS avec RDS (`--base`) |
| AC7 | `auth can-i` de chaque compte de service applicatif : aucun Secret lisible dans 9 namespaces ; aucun jeton monté ; pod qui monte un jeton refusé | Prouvé sur k3d ; rejeu EKS |

Session AWS 2, après `up.sh` : `bash tools/controle-cloisonnement.sh --contexte <contexte EKS> --base "$(terraform -chdir=infra/ephemere output -raw adresse_rds)"`, puis consigner la sortie dans `docs/mesures/US-006/`.

### Session AWS 2 du 2026-12-09

`tools/controle-cloisonnement.sh` sur EKS avec RDS : **163 ok, 0 ko, 1 non applicable** ([cloisonnement-eks-2026-12-09.txt](../docs/mesures/US-006/cloisonnement-eks-2026-12-09.txt)).

| AC | Résultat sur EKS |
|---|---|
| AC1 | Refus par défaut en entrée et en sortie dans les 7 namespaces, politiques des charts présentes ; ALB vers NodePorts : HTTPS 200 et X17 du contrôle après déploiement |
| AC2 | 35 contrôles verts (privilégié, `hostNetwork`, `hostPath` refusés ; pod conforme admis) |
| AC3 | 20 contrôles verts avec les NodePorts réécrits depuis Terraform |
| AC4 | 42 contrôles verts, KEDA réel installé |
| AC5 | Jeton IMDSv2 refusé au Contrôle, à la Place de marché sans étiquette et à `default` ; IMDSv1 en 401 ; jeton puis identifiants obtenus par la seule Place de marché étiquetée ; aucune sortie vers l'IMDS hors exception dans chaque namespace. Fluent Bit et Cluster Autoscaler (ligne « non applicable » du script, écrite avant leur installation) : accès prouvé par leur fonctionnement, journaux dans CloudWatch ([observabilité](../docs/mesures/US-014-015/observabilite-aws-2026-12-09.txt), `MO1-imds`) et nœud ajouté ([autoscaler](../docs/mesures/charge/2026-12-09T1646Z-aws-autoscaler/evenements.md)) |
| AC6 | 33 contrôles verts, base RDS comprise (Contrôle refusé, X19) |
| AC7 | 11 contrôles verts : aucun Secret lisible hors namespace, aucun jeton monté |

Reste : retirer la ligne « non applicable » du script (Fluent Bit et Cluster Autoscaler désormais installés) et brancher le contrôle dans `up.sh` (décision du 2026-12-07).

### Décisions et risque accepté (Martin, 2026-12-07)

- Risque résiduel accepté par Martin pour le POC : sur EKS, les namespaces sans politique réseau (`kube-system`, puis `keda` et la collecte des journaux) partagent le groupe de sécurité des nœuds, que RDS accepte : ils joignent la base au niveau réseau. Fermeture possible plus tard par groupes de sécurité par pod (V1).
- Quotas larges conservés jusqu'à la mesure AWS.
- Namespace `default` restreint (DNS et Internet hors plages privées, `k8s/socle.yaml`).
- Contrôle de cloisonnement lancé à la main en session AWS 2, puis branché dans `up.sh` une fois prouvé.
- Filtre IMDS (`tools/sortie-sans-imds.jq`) élargi à Fluent Bit et au Cluster Autoscaler quand US-014 et US-017 les installeront.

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
| Rapport de test | [US-006-rapport-tests.md](../docs/rapports/tests/US-006-rapport-tests.md) (k3d, 2026-12-07 ; EKS, 2026-12-09) |
| Rapport de revue de code | [US-006-revue-code.md](../docs/rapports/revues/US-006-revue-code.md) (2026-12-07, retours traités) |
| Validation Martin | AAAA-MM-JJ |
| Livraison (PR / merge) | |

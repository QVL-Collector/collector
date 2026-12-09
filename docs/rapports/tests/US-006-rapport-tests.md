# Rapport de tests — US-006 Cloisonnement du cluster

| Champ | Valeur |
|---|---|
| US | [US-006](../../../backlog/US-006-cloisonnement-cluster.md) |
| Branche | `feat/US-006-cloisonnement-cluster`, basée sur la branche d'US-007 : premier banc sur le commit `e78235f` ; banc rejoué après les retours de revue sur `d28048e` et les corrections non commitées (2026-12-07) |
| Date | 2026-12-07 |
| Fonction | DevOps, Test |
| Périmètre | `infra/k8s/application.yaml`, `infra/k8s/admission.yaml`, `infra/k8s/nodeports-autorises.yaml`, `infra/k8s/socle.yaml`, politiques des charts `infra/application` et `infra/canal`, `tools/up-flux.sh` |
| Environnement | Cluster k3d dédié `k3d-collector-us006` (k3s 1.35.5, un serveur et un agent, politiques réseau appliquées par kube-router), supprimé en fin de banc. Aucune action AWS |
| Outils | `tools/k3d-cloisonnement.sh` (banc), `tools/controle-cloisonnement.sh` (contrôle, même script sur EKS), `helm lint`, `shellcheck` 0.11.0 (image de la CI), `tools/tests/sortie-sans-imds.sh` |
| Trace | [cloisonnement-k3d-2026-12-07.txt](../../mesures/US-006/cloisonnement-k3d-2026-12-07.txt) |
| Verdict | **157 contrôles verts, 0 rouge, 1 non applicable (IMDS hors EKS)**. AC1 à AC4, AC6 et AC7 prouvés en local ; **EKS (2026-12-09) : 163 verts, 0 rouge, 1 non applicable, AC1 à AC7 prouvés** (section « Session AWS 2 ») |

## Méthode

- **Banc** : namespaces, refus par défaut, quotas et admission posés comme par `up-flux.sh` ; chart du canal et chart de l'application installés avec des empreintes factices (pods non démarrés, mais politiques réseau, Services NodePort, HPA et quotas réels) ; rendu AWS du chart, crochets de migration compris, soumis à l'admission par `--dry-run=server` ; aucun événement `FailedCreate` une fois tous les pods créés (attente bornée à 120 s, plus de pause fixe) (aucun pod du chart refusé par Pod Security, l'admission ou les quotas). CRD `ScaledObject` minimale pour exercer la règle KEDA.
- **Admission** (AC2 à AC4, AC7) : chaque manifeste non conforme est soumis par `--dry-run=server` ; le refus n'est compté vert que si le motif est celui attendu pour ce cas (`PodSecurity` pour AC2, `collector-exposition` pour AC3, `collector-plafonds` pour AC4, `collector-jeton-compte-service` pour AC7) ; un refus d'une autre origine, quota compris, est compté rouge ; chaque refus a son témoin admis (pod conforme, plafond exact, NodePort de la liste).
- **Réseau** (AC1, AC6) : une sonde `curlimages/curl` (épinglée par empreinte, conforme à `restricted`) par service, portant ses étiquettes, écoute sur ses ports ; jamais prête, elle reste hors des Services. Flux autorisés testés d'abord (avec reprise, le temps que kube-router programme les règles), refus ensuite (`nc -z`, 3 s).
- **Droits** (AC7) : `kubectl auth can-i --list` en usurpant chaque compte de service applicatif avec ses groupes (`system:serviceaccounts`, `system:serviceaccounts:<ns>`, `system:authenticated`), témoin positif sur un compte système pour prouver que l'usurpation fonctionne.

## Résultats par AC

| AC | Scénario | Résultat | Verdict |
|---|---|---|---|
| AC1 | Refus par défaut en entrée et en sortie dans front, identite, canal, place-de-marche, controle, interactions, transactions ; politiques des charts présentes ; DNS résolu par le Contrôle, refusé au front (non déclaré) ; flux non déclarés refusés (Contrôle vers API et gestion de la Place de marché, Transactions vers Interactions, Internet) | 10 + flux d'AC6 verts | **Prouvé en local** ; ALB vers NodePorts : à prouver en session AWS 2 (HTTPS 200 du contrôle après déploiement) |
| AC2 | Pods privilégié, `hostNetwork`, `hostPath` refusés dans les 7 namespaces (`violates PodSecurity "restricted:latest"`), pod conforme admis, PSS `restricted` en enforce | 35 verts | **Prouvé en local** ; rejeu EKS |
| AC3 | `LoadBalancer` refusé dans les 7 namespaces et `default` ; NodePort sans port, ou 31999 hors liste, refusé ; les 5 NodePorts du chart admis à la mise à jour, refusés s'ils sont déplacés | 20 verts | **Prouvé en local** ; rejeu EKS avec les NodePorts réécrits depuis Terraform |
| AC4 | Par namespace : Deployment au plafond + 1 refusé, au plafond admis ; HPA et ScaledObject au plafond + 1 refusés ; Deployment et StatefulSet existants mis à l'échelle au-delà refusés ; quota `plafonds` posé | 42 verts | **Prouvé en local** (KEDA par CRD minimale) ; rejeu EKS avec KEDA (US-026) |
| AC5 | Union des politiques de sortie sans IMDS dans chaque namespace applicatif (`sortie-sans-imds.jq`) | 7 verts, IMDS réel non applicable | **À prouver en session AWS 2** |
| AC6 | 32 flux : base (3 autorisés ; Contrôle X19, front, pod intrus du namespace, pod de `default` refusés), broker (3 autorisés ; Transactions, front, intrus, `default`, console 15672 refusés), Keycloak (3 autorisés ; Contrôle, front, `default` X19, gestion 9000 refusés), « réserver » 8081 (Transactions autorisé ; Interactions, Contrôle, front, intrus, `default` refusés, X12) | 32 verts | **Prouvé en local** ; rejeu EKS avec RDS |
| AC7 | Aucun des 8 comptes de service applicatifs ne lit de Secret dans les 7 namespaces, `collector` et `kube-system` ; aucun pod applicatif ne monte de jeton ; pod qui monte un jeton refusé (`collector-jeton-compte-service`) | 11 verts | **Prouvé en local** ; rejeu EKS |

## À prouver en session AWS 2

Après `up.sh`, depuis la racine du dépôt :

```bash
bash tools/controle-cloisonnement.sh --contexte <contexte EKS> \
  --base "$(terraform -chdir=infra/ephemere output -raw adresse_rds)" | tee docs/mesures/US-006/cloisonnement-eks-<date>.txt
```

Sur EKS (détecté par `providerID aws://`), le script ajoute AC5 : jeton IMDSv2 refusé au Contrôle, à une Place de marché sans `collector/acces-aws` et à `default` ; IMDSv1 en 401 depuis le pod autorisé ; jeton puis identifiants du rôle obtenus (200, jamais affichés) par la seule Place de marché étiquetée ; S3 joignable par elle seule. Fluent Bit et le Cluster Autoscaler ne sont pas déployés : leur accès à l'IMDS sera prouvé à leur installation (US-014, US-017).

## Session AWS 2 du 2026-12-09 (EKS)

Trace : [cloisonnement-eks-2026-12-09.txt](../../mesures/US-006/cloisonnement-eks-2026-12-09.txt), lancée à la main après `up.sh` avec `--base` (RDS). **163 verts, 0 rouge, 1 non applicable.**

| AC | Résultat | Verdict |
|---|---|---|
| AC1 | 10 verts : refus par défaut dans les 7 namespaces, flux des charts présents ; ALB vers NodePorts : HTTPS 200 et X17 vert ([contrôle après déploiement](../../mesures/US-004/controle-20261209T1507Z.txt)) | **Prouvé sur EKS** |
| AC2 | 35 verts | **Prouvé sur EKS** |
| AC3 | 20 verts, NodePorts réécrits depuis Terraform | **Prouvé sur EKS** |
| AC4 | 42 verts, KEDA réel | **Prouvé sur EKS** |
| AC5 | 12 verts : jeton IMDSv2 refusé au Contrôle, à la Place de marché sans étiquette et à `default` ; IMDSv1 en 401 ; jeton et identifiants obtenus par la seule Place de marché étiquetée. Ligne non applicable (Fluent Bit, Cluster Autoscaler) : accès prouvé par leur fonctionnement (journaux dans CloudWatch, `MO1-imds` vert ; nœud ajouté par le Cluster Autoscaler) | **Prouvé sur EKS** |
| AC6 | 33 verts, base RDS comprise | **Prouvé sur EKS** |
| AC7 | 11 verts | **Prouvé sur EKS** |

Suites : retirer la ligne non applicable du script, brancher le contrôle dans `up.sh`.

## Contrôles statiques

| Contrôle | Résultat |
|---|---|
| `helm lint infra/application` (valeurs k3d et AWS) | Vert |
| `shellcheck --severity=warning` sur les scripts touchés (image de la CI, rejoué après les retours de revue) | Vert |
| `bash tools/tests/sortie-sans-imds.sh` (nouveau cas : socle d'US-006) | 24 cas verts |
| `bash tools/tests/garde-fous-cout.sh` (rejoué après les retours de revue) | 86 cas verts |
| `bash tools/ci/trivy.sh config infra infra` (charts et `infra/k8s`) | Aucun constat bloquant (0 critique, 0 élevé ; 16 moyens, 108 faibles) |

## Écarts et réserves

- **Risque résiduel accepté par Martin pour le POC (2026-12-07)** : sur EKS, les namespaces sans politique réseau (`kube-system`, puis `keda` et la collecte des journaux) partagent le groupe de sécurité des nœuds, que RDS accepte : ils joignent la base au niveau réseau. Fermeture possible plus tard par groupes de sécurité par pod (V1).
- Décisions actées le même jour : quotas larges conservés jusqu'à la mesure AWS ; namespace `default` restreint ; contrôle de cloisonnement lancé à la main en session AWS 2, puis branché dans `up.sh` une fois prouvé ; filtre IMDS élargi à Fluent Bit et au Cluster Autoscaler quand US-014 et US-017 les installeront.
- `sortie-base` utilise sur AWS les sous-réseaux privés, qui portent aussi les pods : un service à base peut joindre le port 5432 d'un pod (aucun n'écoute ce port).
- `sortie-base-migration` (posée avant le chart) ouvre 5432 vers toute adresse hors IMDS pour les pods de migration.

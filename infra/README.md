# infra — IaC de l'environnement AWS

Deux configurations racines Terraform, sans module interne ([D11](../docs/decisions/D11-iac-allumage-cout.md)). État local hors dépôt (`*.tfstate` ignoré), aucun secret dans l'état, Helm hors de Terraform. Scripts d'allumage et d'extinction dans [tools/](../tools/).

| Racine | Contenu | Cycle de vie |
|---|---|---|
| `persistant/` | Zone Route 53 `collector.qvl-project.com`, CAA `amazon.com` (ME7), certificat ACM `collector.qvl-project.com` + `*.collector.qvl-project.com` et son CNAME de validation, budget `collector-budget` (G6), configuration du bucket des photos (accès public bloqué, SSE-S3, refus hors TLS, D07 MS7), groupes de journaux `/collector/app` (7 j) et `/collector/audit` (30 j, D09 MO7) et trois requêtes Logs Insights enregistrées (parcours par corrélation, audit, messages écartés ; gratuites), clé KMS `alias/collector-secrets-eks` des Secrets EKS (rotation, suppression différée 7 j, AWS-0039) | Appliquée par `tools/bootstrap.sh`, rejouable sans effet ; zone, certificat et audit protégés par `prevent_destroy` |
| `ephemere/` | VPC sur deux zones, NAT unique, point de terminaison S3, ALB (TLS 1.2 minimum, HSTS, 80 → 443, 404 hors liste blanche), alias DNS, RDS PostgreSQL privée ; cluster EKS (D03, verdict XP01 du 2026-11-20) aux Secrets chiffrés par la clé KMS persistante, modèle de lancement IMDSv2 à 2 sauts, node group de 3 nœuds au repos et 4 au plus (étiquettes d'autodécouverte du Cluster Autoscaler sur son groupe Auto Scaling), cible de l'ALB par NodePort | Créée par `tools/up.sh`, détruite par `tools/down.sh` à chaque session |

Versions épinglées : Terraform 1.14.5, provider AWS 6.70.0 (`.terraform.lock.hcl` versionné dans chaque racine).

## Couche persistante : `tools/bootstrap.sh`

La zone, le certificat, son CNAME de validation et le budget ont été créés en CLI par XP00. Les blocs `import` de `persistant/import.tf` les reprennent au premier `apply`, sans recréation. Le bucket des photos est créé en CLI par `bootstrap.sh` (SCP du lab : `aws_s3_bucket` échoue, D07), puis configuré par les ressources `aws_s3_bucket_*` ; son nom `collector-photos-<empreinte du compte>` est calculé à l'identique par Terraform et `tools/lib.sh`, sans numéro de compte dans le dépôt. Les groupes de journaux `/collector/app` et `/collector/audit` sont créés par Terraform avant Fluent Bit : sinon Fluent Bit les crée lui-même, sans rétention. La clé KMS des Secrets EKS (Trivy AWS-0039, décision de Martin du 2026-11-20) est persistante, car une clé créée à chaque session laisserait derrière elle une clé en suppression différée, facturée ; `infra/ephemere` la lit par son alias.

1. Copier `persistant/persistant.auto.tfvars.example` en `persistant.auto.tfvars` (ignoré par git) et renseigner l'ARN du certificat, le nom du CNAME de validation et l'adresse des alertes.
2. `bash tools/bootstrap.sh` : bucket créé s'il manque, puis `plan` ; **tout plan qui détruit ou remplace une ressource est refusé**. Premier lancement attendu : 4 imports, CAA, `aws_acm_certificate_validation`, configuration du bucket, 2 groupes de journaux, 3 requêtes enregistrées, clé KMS et alias des Secrets EKS, mises à jour d'étiquettes. Second lancement : « aucun changement » (AC1).
3. Copier l'état hors poste, chiffré (MI2).

## Couche éphémère

- Variables fournies par `tools/up.sh` : `session`, `ip_admin`. Surcharges dans `ephemere.auto.tfvars` (modèle `.example`).
- Garde-fous de l'IaC (G4) : version EKS ≥ 1.35, 1 à 4 nœuds au démarrage (3 par défaut), plafond 2 à 4, rétention des journaux ≤ 7 jours ; un `plan` hors plafond échoue avant toute création.
- `alb_ouvert` reste `false` : `up.sh` le force par `-var` (au-dessus de tout `*.auto.tfvars`) ; une précondition refuse `true` sans `preuve_controle` égale à la session, posée par `tools/alb.sh ouvrir` après un contrôle vert (ME5, US-004 AC10). ME4 et ME8 restent à prouver avant la démonstration.
- IMDS : limite de sauts 2 par défaut (D03, 2026-10-26) ; politique de sortie sans `169.254.169.254/32` dans chaque namespace applicatif, `default` compris (`k8s/socle.yaml`, constat XP01 session 1), vérifiée par le contrôle après déploiement sur l'union des politiques de chaque namespace (`tools/sortie-sans-imds.jq`) ; refus effectif (jeton IMDSv2 refusé hors Place de marché, IMDSv1 refusé, rôle obtenu par la seule Place de marché) prouvé par `tools/controle-cloisonnement.sh` (US-006 AC5).
- Descriptions des règles de groupes de sécurité en ASCII sans apostrophe : EC2 refuse l'apostrophe (XP01 session 1).

## Cluster

| Chemin | Contenu |
|---|---|
| `k8s/socle.yaml` | Politique `sortie-sans-imds` du namespace `default` : DNS, puis Internet hors plages privées et lien local (ni IMDS, ni base, ni broker, ni pods, US-006 AC6) ; appliqué par `up-flux.sh` avant tout chart |
| `k8s/secrets-autorises.txt` | Secrets que chaque application peut monter (X20) ; tout autre montage rend le contrôle rouge |
| `k8s/application.yaml` | Namespaces de l'application (un par service, `front` compris ; `collector` pour Flux, le compte `deployeur` et les versions Helm), Pod Security `restricted`, refus par défaut en entrée et en sortie, DNS, sortie 5432 des pods de migration (le premier crochet précède les politiques du chart ; `base-locale` couvre k3d, où un `ipBlock` ne couvre pas les adresses des pods) ; appliqué par `tools/up-flux.sh` avant les Secrets (US-006 AC1, US-007) |
| `k8s/nodeports-autorises.yaml` | Liste des NodePorts admis (`kube-system/collector-nodeports-autorises`, valeurs de `values.yaml`) : créée par `up-flux.sh` seulement si absente, puis réécrite depuis les sorties Terraform, jamais remise aux valeurs par défaut à une relance (US-006) |
| `k8s/admission.yaml` | Admission native (D03 MS5, US-006) : `collector-exposition` refuse tout Service `LoadBalancer` et tout NodePort absent de `kube-system/collector-nodeports-autorises` (clé `<namespace>.<service>`, hors de portée du compte `deployeur`) ; `collector-plafonds` refuse Deployment, StatefulSet, mise à l'échelle, HPA et ScaledObject au-delà de `collector/plafond-repliques` ; `collector-jeton-compte-service` refuse tout pod qui monte un jeton de compte de service dans un namespace `collector/cloisonnement: actif` ; appliqué par `up-flux.sh` avant les Secrets |
| `k8s/observabilite.yaml` | Namespaces `observabilite` (PSS `restricted`) et `journaux` (Fluent Bit, `privileged` pour le seul hostPath `/var/log`), refus par défaut, DNS et API, relevés de Prometheus (9091 des services, 15692 du broker, kubelet), IMDS pour le seul Fluent Bit étiqueté `collector/acces-aws` ; appliqué par `up-observabilite.sh` |
| `observabilite/` | Prometheus, Grafana, Fluent Bit (valeurs des charts tiers), relevés, règles d'alerte et tableaux de bord (D09, US-014, US-015, [README](observabilite/README.md)) |
| `k8s/keda.yaml`, `k8s/keda-valeurs.yaml`, `k8s/keda-authentification.yaml` | KEDA 2.21.1 (US-026 ; 2.21.0 écarté : 6 à 7 vulnérabilités élevées corrigeables par image selon Trivy), posé par `tools/up-flux.sh` avec la session du poste et non par Flux (CRD, `ClusterRole` et `APIService` hors des droits du `deployeur`) : namespace `keda` en PSS `restricted`, images épinglées par empreinte ; sortie DNS, 443, 6443 sans IMDS et 15672 du broker ; entrée refusée par défaut, sauf 6443 (serveur de métriques) et 9443 (webhooks) depuis le plan de contrôle et 9666 (opérateur) depuis `keda` ; `rbac.enabledCustomScaledRefKinds: false` (sans lui, la `ClusterRole` du chart donne un `get` sur toute ressource, Secrets compris) et `restrict.secret` : opérateur et serveur de métriques limités aux Secrets de `keda` (`auth can-i get secrets` vérifié par `controle-apres-deploiement.sh`, X20 `droits-keda`) ; `ClusterTriggerAuthentication` `canal-supervision` (Secret `keda/canal-supervision` posé par `infra/canal/outils/kubernetes.sh`) |
| `k8s/autoscaler.yaml`, `k8s/autoscaler-valeurs.yaml` | AWS seulement : Cluster Autoscaler (US-016 AC4, chart officiel 9.61.0, image 1.35.3 épinglée par empreinte), posé par `tools/up-flux.sh` comme KEDA ; node group découvert par ses étiquettes, plancher 3 et plafond 4 lus sur le groupe Auto Scaling ; identité : le `LabRole` du nœud par l'IMDS (le lab interdit de créer un rôle, ni IRSA ni Pod Identity, D09), seule exception à la sortie sans IMDS avec la Place de marché (`tools/sortie-sans-imds.jq` : namespace `autoscaler`, étiquettes `app.kubernetes.io/name: cluster-autoscaler` et `collector/acces-aws: "true"`) ; namespace en PSS `restricted`, refus par défaut, sortie DNS et 443 sans `169.254.0.0/16` ; aucun Secret monté ; réduction après 2 min de nœud inutile |
| `k8s/base-locale.yaml` | k3d seulement : PostgreSQL de session à la place de RDS, mot de passe maître dans le Secret `base-maitre` posé par `up-flux.sh` |
| `application/` | Chart de l'application : quatre services, front, Keycloak, migrations, flux réseau autorisés ([README](application/README.md)) |
| `flux/` | `controleurs.yaml` : `Role` des contrôleurs Flux limitée à `collector` (à la place de `crd-controller` et de `cluster-admin`) et sortie DNS, 443, 6443 sans IMDS ; `deployeur.yaml` : compte `deployeur` des `HelmRelease`, `ClusterRole` liée par `RoleBinding` dans chaque namespace applicatif, Secrets dans `collector` seul, usurpation réservée au contrôleur Helm ; `sources.yaml` : `main` (chart) avec `env/demo` (empreintes) incluse, épinglées par `up-flux.sh` sur les commits vérifiés ; `releases.yaml` : canal puis application, retour arrière automatique (US-007) |
| `ephemere/application.tf` | Règles de l'ALB vers les API (`/marche/*`, `/interactions/*`, `/transactions/*`) et `auth.` (liste blanche et refus des traversées de XP03), `application_active` vrai par défaut ; `/interne` en 404, aucun chemin `interne` admis par validation ; NodePorts en sortie `nodeports_application`, lus par `up-flux.sh` |

## Cloisonnement du cluster (US-006)

`bash tools/controle-cloisonnement.sh --contexte <contexte> [--base <hôte>]` rejoue AC1 à AC7 sur un cluster déployé, k3d ou EKS : admission par `--dry-run=server` (rien n'est créé), flux réseau entre sondes `curlimages/curl` qui portent les étiquettes des services (jamais prêtes, donc hors des Services, supprimées en sortie), droits par `kubectl auth can-i` en usurpant chaque compte de service applicatif. Sur EKS, `--base` reçoit l'adresse RDS (`terraform -chdir=infra/ephemere output -raw adresse_rds`) et les contrôles IMDS s'ajoutent. Banc local sans AWS ni images : `bash tools/k3d-cloisonnement.sh` (cluster dédié, supprimé en sortie). Rapport : [US-006](../docs/rapports/tests/US-006-rapport-tests.md).

Décisions et risque accepté (Martin, 2026-12-07) :

- Risque résiduel accepté par Martin pour le POC : sur EKS, les namespaces sans politique réseau (`kube-system`, puis `keda` et la collecte des journaux) partagent le groupe de sécurité des nœuds, que RDS accepte : ils joignent la base au niveau réseau. Fermeture possible plus tard par groupes de sécurité par pod (V1).
- Quotas larges conservés jusqu'à la mesure AWS.
- Namespace `default` restreint (DNS et Internet hors plages privées, `k8s/socle.yaml`).
- Contrôle de cloisonnement lancé à la main en session AWS 2, puis branché dans `up.sh` une fois prouvé.
- Filtre IMDS (`tools/sortie-sans-imds.jq`) élargi à Fluent Bit et au Cluster Autoscaler quand US-014 et US-017 les installeront.

## Contrôles hors AWS

```bash
terraform -chdir=infra/persistant init -backend=false && terraform -chdir=infra/persistant validate
terraform -chdir=infra/ephemere init -backend=false && terraform -chdir=infra/ephemere validate
terraform fmt -check -recursive infra
helm lint infra/application -f infra/application/valeurs-aws.yaml -f <empreintes>
bash tools/ci/trivy.sh config infra infra
```

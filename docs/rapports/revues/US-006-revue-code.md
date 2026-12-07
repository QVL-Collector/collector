# US-006 — Revue de code

| Champ | Valeur |
|---|---|
| US | [US-006 — Cloisonnement du cluster : politiques réseau, admission, IMDS](../../../backlog/US-006-cloisonnement-cluster.md) |
| Branche | `feat/US-006-cloisonnement-cluster` (HEAD `d28048e`, 2 commits sur la branche d'US-007), revue par `git diff HEAD~2..HEAD` (13 fichiers, +1222/-8) |
| Date | 2026-12-07 |
| Périmètre | `infra/k8s/admission.yaml` (nouveau), `infra/k8s/application.yaml` (étiquettes, comptes `default`, quotas, `LimitRange`), `infra/k8s/socle.yaml` ; `tools/controle-cloisonnement.sh`, `tools/k3d-cloisonnement.sh` (nouveaux), `tools/up-flux.sh`, `tools/tests/sortie-sans-imds.sh` ; `infra/README.md`, `tools/README.md` ; backlog, rapport de tests et trace k3d |
| Références | [D03](../../decisions/D03-hebergement-orchestration.md) (MS3 à MS5, X12, X16, X18, X19) ; [rapport de tests](../tests/US-006-rapport-tests.md) ; revue précédente [US-007](US-007-revue-code.md) (chart, Flux, `deployeur`) |
| Hors revue (connu) | AC5 (IMDS réel) et rejeu EKS, prévus en session AWS 2 ; Fluent Bit et Cluster Autoscaler (US-014, US-017) ; KEDA réel (US-026) |
| Verdict | **Fusionnable après correction** (0 bloquante, 1 majeure, 5 mineures, 4 suggestions) |

## Vérifications exécutées

Aucun appel à l'API AWS, aucune commande `kubectl`, aucune écriture Git.

| Commande / vérification | Résultat |
|---|---|
| `bash tools/tests/sortie-sans-imds.sh` | « Tous les cas passent », nouveau cas du socle d'US-006 compris |
| `bash -n` sur `controle-cloisonnement.sh`, `k3d-cloisonnement.sh`, `up-flux.sh` | Syntaxe valide |
| Recherche de `\r` dans le diff, `.gitattributes` | 0 CRLF ; `*.sh text eol=lf` et `* text=auto eol=lf` couvrent les nouveaux fichiers |
| `tools/lib.sh` | `MSYS_NO_PATHCONV=1`, `AWS_REGION` exportés (utilisés sous `set -u` par `controle-cloisonnement.sh:385`) ; `RACINE_TOOLS` en chemin natif pour `jq -f` |
| Comptes de service des pods dans les namespaces étiquetés `collector/cloisonnement: actif` | `automountServiceAccountToken: false` partout : `_aides.tpl:20` (tous les Deployments et Jobs du chart, `migrations.yaml:25`, `rejeu.yaml:21`), `canal/templates/statefulset.yaml:24`, `canal/outils/verifier.sh:87`. `collector` (Flux, Job d'amorçage) n'est pas étiqueté : Flux n'est pas touché par `collector-jeton-compte-service` |
| Quotas contre requests/limits du chart (valeurs AWS, pics de déploiement compris) | `identite` : Keycloak 500m/768Mi/1280Mi en `Recreate` (`identite.yaml:12-13`), sous 1 CPU/2Gi/3Gi. `place-de-marche` : 6 pods HPA + 2 de surcroît (25 %) = 800m, 512Mi, 2Gi limités, sous 2/2Gi/4Gi ; 12 pods. `front` : 8 × 50m/32Mi/64Mi, sous 1/1Gi/2Gi ; 10 pods. `canal` : 500m/512Mi/1Gi (`canal/values.yaml:11-12`), sous 1/1Gi/2Gi. `LimitRange` max 2Gi > plus grande limite (1280Mi) |
| Plafonds contre le chart | front 6 (HPA max 6), place-de-marche 6 (HPA max 6), identite 1 et canal 1 (1 réplique), controle/interactions/transactions 3 (1 réplique) : aucun objet du chart refusé |
| Taille des nœuds EKS (`infra/ephemere`, `type_noeuds` = `t3.medium`, 2 à 4 nœuds) | Les quotas sont des plafonds, pas des réservations ; la somme des requests au maximum des HPA (~2,3 CPU, ~2,1Gi hors système) tient sur 2 nœuds |
| NodePorts : `admission.yaml:7-11`, `values.yaml`, sorties Terraform (`application.tf:19-48`, `variables.tf:157-160`) | Valeurs identiques (30080 à 30084) ; clés `<namespace>.<service>` conformes aux Services NodePort réels (`front`, `keycloak-alb`, `place-de-marche`, `interactions`, `transactions`) |
| Portée du compte `deployeur` (`infra/flux/deployeur.yaml`) | Aucune liaison dans `kube-system`, aucun droit sur `namespaces`, `validatingadmissionpolicies*`, `resourcequotas`, `limitranges` : la liste des NodePorts, les étiquettes de plafond et les quotas sont hors de sa portée ; `replicasets` en lecture seule |
| CEL de `collector-plafonds` | `request.resource.group` vaut `apps` pour `deployments/scale` (objet `Scale`, `spec.replicas`) ; HPA `autoscaling/v1` converti en v2 (`matchPolicy: Equivalent` par défaut) ; `/status` non intercepté ; `ScaledObject` sans `maxReplicaCount` compté à 100 (défaut KEDA), donc refusé ; HPA `keda-hpa-*` créés par KEDA aussi plafonnés |
| Politiques réseau et Flux | Aucune politique de `collector` modifiée ; `socle.yaml` ne touche que `default`, où aucun script de déploiement ne lance de pod (recherche `-n default`, `kc run`) ; Job d'amorçage dans `collector` |
| Commentaires | Seuls les en-têtes d'usage des scripts (convention existante, cf. `up-flux.sh:2-10`, lus par `usage()`) ; aucun commentaire dans les YAML |
| Secrets | Aucun secret, aucune adresse ni compte dans le diff ni dans la trace k3d (sortie passée par `masquer`) |
| Trace `docs/mesures/US-006/cloisonnement-k3d-2026-12-07.txt` | 157 ok, 0 ko, 1 na ; les refus d'AC3 portent bien le motif `ValidatingAdmissionPolicy collector-exposition` |

`shellcheck` n'est pas installé sur le poste : le résultat vert du rapport de tests (image de la CI) n'a pas été rejoué.

## Points forts

- **Admission native, sans contrôleur tiers** (`admission.yaml`) : conforme à MS5 de D03, `failurePolicy: Fail` partout, `parameterNotFoundAction: Deny` (fermé si la liste disparaît), `kube-system` seul exclu de l'exposition. La règle NodePort exige un `nodePort` fixé et égal à celui de la liste, pour chaque port, ce qui ferme aussi l'allocation automatique (`admission.yaml:39-42`).
- **Plafonds sans contournement** (`admission.yaml:65-93`) : Deployment, StatefulSet, leurs `/scale`, HPA et `ScaledObject` (défaut 100 refusé) passent par la même expression ; le plafond est lu sur le namespace (`namespaceObject`), que `deployeur` ne peut pas modifier.
- **Une seule source des NodePorts sur AWS** : `up-flux.sh:153-169` réécrit la liste d'admission depuis les mêmes sorties Terraform que les valeurs passées au chart (`lire_ports`), avec `echec` sur un port sans Service connu.
- **Socle `default` resserré** (`socle.yaml:10-19`) : DNS puis Internet hors RFC 1918 et lien local. Un pod quelconque ne joint plus RDS, le broker ni les pods ; le filtre `sortie-sans-imds.jq` reste vert (cas ajouté dans `tools/tests/sortie-sans-imds.sh:30`).
- **Contrôle qui prouve et ne crée rien** (`controle-cloisonnement.sh`) : admission par `--dry-run=server`, chaque refus a son témoin admis, un refus pour une autre raison est compté rouge (`admission()`, `:63-77`). Les sondes portent les étiquettes des services mais restent hors des Services (readiness `false`), et ne sont pas adoptées par les ReplicaSets (pas de `pod-template-hash`) ni par le StatefulSet (nom hors ordinal). Témoin positif d'usurpation avant le contrôle des Secrets (`:399-404`).
- **AC5 préparé sans fuite** : les identifiants IMDS ne sortent jamais du pod, seul le code HTTP est remonté (`:373-379`).
- **Quotas cohérents avec le chart et le banc** : `services.loadbalancers: 0` partout, `services.nodeports` à 0 là où aucun NodePort n'existe (`canal`, `controle`, `collector`), `LimitRange` pour que `requests.cpu`/`limits.memory` du quota ne refusent pas un pod sans ressources.
- **Documentation à jour** dans le même commit : `infra/README.md` (table du cluster, section dédiée), `tools/README.md`, US et sprint 3.

## Issues

### Bloquantes

Aucune.

### Majeures

1. `tools/k3d-cloisonnement.sh:40`, `:100-101` — **le garde-fou « cluster déjà présent » supprime le cluster qu'il protège.**
   Constat : le `trap supprimer_cluster EXIT` est posé avant `creer_cluster`. Si le cluster existe déjà, `echec` sort en 1, le `trap` s'exécute avec `GARDER=0` et lance `k3d cluster delete "$NOM_CLUSTER"`. Le message affiché (« déjà présent : k3d cluster delete … ») laisse croire que rien n'a été touché. Cas concrets : relance après un `--garder`, ou `--nom` pointé par erreur sur le cluster k3d de développement (base `base-locale` et Secrets de session perdus).
   Correction : poser le `trap` seulement une fois le cluster créé par le script, par exemple déplacer `trap supprimer_cluster EXIT` après `creer_cluster`, ou au début de `creer_cluster` juste après `k3d cluster create`. Dev : devops.

### Mineures

1. `tools/controle-cloisonnement.sh:58-61`, `:68-73` — **le motif de refus attendu n'est pas vérifié par cas.**
   Constat : `motif()` accepte indifféremment Pod Security, n'importe quelle `ValidatingAdmissionPolicy` ou `exceeded quota`. Dans les namespaces applicatifs, un `LoadBalancer` (`:158-160`) ou un NodePort hors liste dans `place-de-marche` (quota `services.nodeports: 1` déjà consommé) serait aussi refusé par le quota. Si `collector-exposition` était cassée, AC3 resterait vert dans ces namespaces ; seul `default` le prouverait. Le rapport de tests annonce pourtant que « le refus n'est compté vert que si le motif est celui attendu ».
   Correction : passer le motif attendu à `admission()` (par exemple `collector-exposition`, `collector-plafonds`, `collector-jeton-compte-service`, `PodSecurity`) et compter rouge un refus d'une autre origine. Dev : devops.

2. `tools/controle-cloisonnement.sh:243` — **la fonction `flux()` masque la CLI `flux`.**
   Constat : le script source `lib.sh`, dont `manifestes_flux` appelle `command -v flux` puis `flux install`. Aucun appel aujourd'hui, mais la fonction serait prise pour la CLI au premier usage, et le nom ne dit pas qu'il s'agit d'un essai de connexion.
   Correction : renommer en `essai_flux` (ou `connexion`) et ses 33 appels. Dev : devops.

3. `tools/controle-cloisonnement.sh:231-233`, `:432` — **course au nettoyage initial.**
   Constat : `retirer_sondes` supprime avec `--wait=false`, puis `poser_sonde` réapplique aussitôt des pods de même nom. Sur une relance rapprochée (rejeu EKS), `kubectl apply` peut viser un pod encore en suppression, qui disparaît ensuite : `wait --for=…Running` échoue et le contrôle sort en `echec` sans verdict.
   Correction : au démarrage seulement, supprimer avec `--wait=true --timeout=60s` (garder `--wait=false` dans le `trap`). Dev : devops.

4. `infra/k8s/admission.yaml:1-11`, `tools/up-flux.sh:174-175` — **chaque relance d'`up-flux.sh` remet la liste des NodePorts aux valeurs par défaut avant de la réécrire.**
   Constat : `kc apply -f admission.yaml` repose les ports figés, puis `poser_nodeports_autorises` les remplace par ceux de Terraform. Si une session surcharge un NodePort (`ephemere.auto.tfvars`), une réconciliation Flux du Service pendant cette fenêtre est refusée et la `HelmRelease` part en remédiation.
   Correction : sortir le ConfigMap d'`admission.yaml` (fichier `nodeports-autorises.yaml` appliqué seulement quand `VALEURS_PORTS` est vide, c'est-à-dire k3d), ou appliquer `admission.yaml` sans le ConfigMap quand la liste vient de Terraform. Dev : devops.

5. `docs/rapports/tests/US-006-rapport-tests.md:6` — **rapport périmé** : « (non commitée) » alors que la branche porte les deux commits revus. Correction : indiquer le commit (`e78235f`) sur lequel le banc a tourné. Dev : devops.

### Suggestions

1. **NodePorts écrits à trois endroits en plus de Terraform** : `values.yaml` (`nodePort` par service), `admission.yaml:7-11` et la table de correspondance `up-flux.sh:157-163`, qui reprend aussi celle de `lire_ports`/`releases_rendues`. Une seule table « clé de valeurs → `<namespace>.<service>` » dans `lib.sh`, utilisée pour le ConfigMap et les `--set`, éviterait la dérive quand un service s'ajoute.

2. **Duplication dans `infra/k8s/application.yaml:272-512`** : 7 `ServiceAccount` `default`, 8 `ResourceQuota` et 7 `LimitRange` identiques à un nom près (240 lignes). Une boucle de rendu (petit chart `infra/k8s` ou `kubectl create … --dry-run` dans `up-flux.sh` depuis une table namespace → plafond/quota) réduirait le fichier et garderait les étiquettes `collector/plafond-repliques` et les quotas alignés.

3. **Plafond hors Deployment/StatefulSet** : `deployeur` peut créer des `Job` (`deployeur.yaml:25-27`) dont `parallelism` n'est pas plafonné. Le quota `pods` borne déjà l'effet ; si on veut que la règle soit complète, ajouter `batch/jobs` avec `spec.parallelism` à `collector-plafonds`. Dans la même logique, `collector-exposition` pourrait refuser `spec.externalIPs` (exposition par les nœuds hors NodePort, CVE-2020-8554) pour une ligne de CEL.

4. `tools/k3d-cloisonnement.sh:91` — **`sleep 15` fixe** avant la lecture des événements `FailedCreate` : sur un poste lent le banc peut conclure trop tôt. Attendre plutôt que chaque Deployment/StatefulSet ait créé ses pods (`status.replicas` égal à `spec.replicas`, boucle bornée), puis lire les événements.

## Verdict

| Sévérité | Nombre |
|---|---|
| Bloquantes | 0 |
| Majeures | 1 |
| Mineures | 5 |
| Suggestions | 4 |

**Fusionnable après correction de la majeure 1.** Le cloisonnement lui-même est solide. Les politiques d'admission ferment les contournements par `/scale`, HPA et `ScaledObject`. La liste des NodePorts est hors de portée de `deployeur`. Les quotas laissent passer le chart AWS, pics de déploiement compris. Aucune politique réseau de Flux n'est modifiée, ce qui écarte le risque de casser la réconciliation en session AWS. Les mineures 1 à 4 sont à traiter avant le rejeu EKS de la session AWS 2, puisque c'est ce script qui produira la preuve. AC5 et le rejeu EKS restent ouverts, comme prévu par l'US.

## Retours traités

Corrections du 2026-12-07, non commitées, sur `d28048e`. Aucune commande AWS.

| Issue | Traitement | Preuve |
|---|---|---|
| Majeure 1 — le garde-fou « cluster déjà présent » supprime le cluster | `tools/k3d-cloisonnement.sh` : refus de démarrer si le cluster existe (message « laissé intact »), `trap supprimer_cluster EXIT` posé dans `creer_cluster` juste après le `k3d cluster create` réussi | Banc `--garder` puis relance sans option : code 1, « cluster collector-us006 déjà présent, laissé intact », cluster toujours listé et joignable (`k3d-collector-us006`), supprimé ensuite à la main. Banc normal : cluster supprimé en sortie (absent de `k3d cluster list`) |
| Mineure 1 — motif de refus non vérifié par cas | `admission()` reçoit le motif attendu à la place de `refuse` : `PodSecurity` (AC2), `collector-exposition` (AC3), `collector-plafonds` (AC4), `collector-jeton-compte-service` (AC7) ; un refus d'une autre origine, quota compris, est compté rouge (« refusé par un autre motif que … ») | Banc : 157 ok, 0 ko, 1 na ; chaque refus porte son motif attendu (21 `PodSecurity`, 15 `collector-exposition`, 28 `collector-plafonds`, 1 `collector-jeton-compte-service`) |
| Mineure 2 — `flux()` masque la CLI `flux` | Renommée `essai_flux`, ses 33 appels aussi | `grep -w flux` : plus aucune fonction ni appel de ce nom ; AC6 vert (32 flux) |
| Mineure 3 — course au nettoyage initial | `attendre_retrait_sondes` au démarrage : suppression puis attente bornée (60 s) de la disparition des sondes, `echec` sinon ; `--wait=false` conservé dans le `trap` | Contrôle relancé sur le cluster gardé dans la seconde qui suit le banc précédent (sondes en suppression) : 157 ok, 0 ko, 1 na |
| Mineure 4 — NodePorts remis aux valeurs par défaut à chaque relance | ConfigMap sortie d'`admission.yaml` vers `infra/k8s/nodeports-autorises.yaml` ; `up-flux.sh` la crée seulement si absente, la réécrit depuis Terraform quand `VALEURS_PORTS` est rempli, puis applique `admission.yaml` (la liste existe avant la liaison) ; banc k3d et `infra/README.md` alignés | Banc : AC3 vert (5 NodePorts de la liste admis, déplacés refusés) ; `shellcheck` vert |
| Mineure 5 — rapport de tests « non commitée » | Champ Branche : premier banc sur `e78235f`, rejeu sur `d28048e` et corrections non commitées | `docs/rapports/tests/US-006-rapport-tests.md` |
| Suggestion 4 — `sleep 15` fixe | `attendre_pods_crees` : chaque Deployment/StatefulSet a créé ses pods (`status.replicas` = `spec.replicas`), 120 s au plus, puis lecture des `FailedCreate` ; `echec` si les pods ne sont pas créés | Banc : charts installés en 6 s au lieu de 15 s fixes, aucun `FailedCreate` |
| Suggestion 1 — NodePorts écrits à plusieurs endroits | Reportée | — |
| Suggestion 2 — duplication dans `application.yaml` | Reportée | — |
| Suggestion 3 — `parallelism` des Jobs et `externalIPs` | Reportée | — |

Contrôles rejoués : `bash tools/k3d-cloisonnement.sh` (157 ok, 0 ko, 1 na, cluster supprimé ; trace [cloisonnement-k3d-2026-12-07.txt](../../mesures/US-006/cloisonnement-k3d-2026-12-07.txt) remplacée, chiffres inchangés), `bash tools/tests/sortie-sans-imds.sh` (24 cas verts), `bash tools/tests/garde-fous-cout.sh` (86 cas verts), `shellcheck --severity=warning` par l'image de la CI (`docker compose -f tools/ci/outils.yml run --rm shellcheck`) sur `controle-cloisonnement.sh`, `k3d-cloisonnement.sh`, `up-flux.sh`, `lib.sh` : vert.

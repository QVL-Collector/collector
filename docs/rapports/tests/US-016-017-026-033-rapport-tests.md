# US-016, US-017, US-026, US-033 — Rapport de preuves (préparation hors ligne)

Date : 2026-12-07. Branche `feat/US-016-017-026-033-charge-et-resilience`. Cluster local jetable `k3d-collector-us016`
(k3s 1.35.5, 1 serveur + 3 agents), supprimé en fin de séance. Aucune commande AWS.

Rapport commun aux quatre US : un seul script (`tools/demo.sh`), un seul tir (`tests/charge/`) et une seule évolution
du chart (`infra/application/`) servent les quatre. Les mesures définitives se prennent en session AWS 3 ; ce rapport
prouve les mécanismes, pas les chiffres d'EKS.

## Livrables

| Livrable | Fichiers |
|---|---|
| HPA CPU Place de marché et front, plancher 2 | `infra/application/values.yaml`, `templates/place-de-marche.yaml`, `templates/front.yaml` |
| Budget d'interruption `minAvailable: 1`, `unhealthyPodEvictionPolicy: AlwaysAllow` (rendu seulement si plancher ≥ 2) | `templates/_aides.tpl` (`collector.pdb`) |
| Répartition : par nœud `DoNotSchedule` (`nodeTaintsPolicy: Honor`, `matchLabelKeys: pod-template-hash`), par zone `ScheduleAnyway` | `templates/_aides.tpl` (`collector.repartition`) |
| Arrêt propre : `preStop` 5 s, front `terminationGracePeriodSeconds: 15` ; sondes existantes conservées : démarrage et vie sur `/sante`, disponibilité sur `/disponibilite` (dépend de la base), front sur `/` | `templates/_aides.tpl` (`collector.arretPropre`) |
| `ScaledObject` KEDA sur la longueur de file (Contrôle 1→3, Interactions 1→2), authentification `ClusterTriggerAuthentication` `canal-supervision` lisant un Secret du seul namespace `keda` | `templates/_aides.tpl` (`collector.keda`), `infra/k8s/keda*.yaml`, `infra/canal/outils/kubernetes.sh` |
| KEDA 2.21.1 (chart Helm officiel, images épinglées par empreinte, `rbac.enabledCustomScaledRefKinds: false` et `restrict.secret`, entrée refusée par défaut sauf 6443, 9443 et 9666, sortie sans IMDS, PSS restricted) | `tools/up-flux.sh` (`installer_keda`), `infra/k8s/keda.yaml`, `infra/k8s/keda-valeurs.yaml` |
| Cluster Autoscaler (AWS, US-016 AC4) : chart 9.61.0, image 1.35.3 épinglée, `LabRole` du nœud par l'IMDS, node group 3 → 4 découvert par étiquettes | `infra/k8s/autoscaler*.yaml`, `tools/up-flux.sh` (`installer_autoscaler`), `tools/sortie-sans-imds.jq`, `infra/ephemere/eks.tf` (`aws_autoscaling_group_tag.autodecouverte`), `infra/ephemere/variables.tf` (`noeuds_souhaites = 3`) |
| Droits du compte `deployeur` de Flux : PDB et `ScaledObject` (`triggerauthentications` retiré) | `infra/flux/deployeur.yaml` |
| Tir k6 en Job (ou depuis le poste), seuils = AC | `tests/charge/catalogue.js`, `soumissions.js`, `resume.js`, `k8s/tir.yaml` |
| Vendeurs de test et jetons par le vrai flux code + PKCE | `tests/charge/jetons-vendeurs.sh` |
| Orchestration rejouable : paliers, perte d'un pod ou d'un nœud, vague, suivi 5 s, bilan par AC, archive ; limite de tir retirée et 429 rejoué en fin de tir (US-027 AC5) ; scénario `--autoscaler` (US-016 AC4) | `tools/demo.sh` |
| Contrôle après déploiement : X20 `droits-keda` (`auth can-i get secrets` de l'opérateur KEDA) | `tools/controle-apres-deploiement.sh` |

## Méthode

`tools/demo.sh --contexte k3d-collector-us016 --profil k3d` : amorçage du catalogue par des vendeurs de test, tir de
consultation en paliers (Job k6 dans le namespace `charge`), vague de soumissions depuis le poste pendant le pic,
perte au pic, suivi toutes les 5 s dans `suivi.csv`, attente du retour au repos, bilan dans `evenements.md`.
Surcharges locales par `helm upgrade` : Place de marché HPA 2→4 (plafond local, 4 agents), front 2→3, `seuilFile` 5
(Contrôle) puis 1 (Interactions, tir 4), `limiteDebit.tirAdresse` 127.0.0.1. Archives : `docs/mesures/charge/`. Tirs 5 et 6 (après la revue) : nouveau cluster, valeurs du chart sans surcharge (Place de marché 1→2 en local, `seuilFile` 5 et 2), images KEDA par empreinte, entrée de `keda` filtrée.

## Tirs

| Tir | Paramètres | Consultation | Observé |
|---|---|---|---|
| 1 `2026-12-07T1043Z-k3d` | pic 60 req/s, vague 20/s 90 s, perte d'un pod | 12 736 requêtes, p95 5 ms, 0,00 % d'erreurs, code 0 | Remplaçant prêt en 5 s ; file du Contrôle 7 au plus (seuil 20) : pas de montée KEDA ; repos 287 s après le tir. Bilan absent de l'archive (script modifié pendant l'exécution, corrigé) |
| 2 `2026-12-07T1055Z-k3d` | pic 500 req/s, vague 40/s 90 s, drain d'un nœud | 102 206 requêtes, 340,7 req/s, p95 126 ms, 0,16 % d'erreurs (délais dépassés pendant le drain), code 0 | HPA 2→4, nouveau pod prêt 9 s après le seuil ; retour à 2 en 70 s ; nœud vidé en 11 s ; front ≥ 1 pod. Vague en échec : son port-forward visait un pod du nœud vidé (artefact k3d, sur AWS la vague passe par l'ALB) |
| 3 `2026-12-07T1105Z-k3d` | pic 100 req/s, vague 40/s 2 min, sans perte, `seuilFile` 5 | 20 936 requêtes, p95 7 ms, 0,00 % d'erreurs, code 0 ; vague code 0 | Place de marché 2→4 ; Contrôle 1→2 prêts 42 s après le début de la vague (file 6), retour à 1 après vidage + 60 s ; Interactions : file 2 au plus, pas de montée |
| 4 `2026-12-07T1119Z-k3d` | après restauration de la base, pic 60 req/s 2 min, vague 40/s 2 min, sans perte, `seuilFile` 5 (Contrôle) et 1 (Interactions) | 9 136 requêtes, p95 6 ms, 0,00 % d'erreurs, code 0 ; vague 9 600 requêtes, 0,00 % d'erreurs, code 0 | Contrôle 1→2 au relevé même où KEDA demande 2 (17 s après le début de la vague), 3 au plus, retour à 1 39 s après le tir ; Interactions : file 4 à 11:23:30, 2 consommateurs prêts au même relevé (pas du suivi ≈ 7 s), 107 s après le début de la vague car la file ne se remplit qu'en aval des décisions du Contrôle ; retour à 1 après vidage ; Place de marché revenue à 2 en 58 s |
| 5 `2026-12-07T1331Z-k3d` (après la revue, nouveau cluster, valeurs du chart : HPA local 1→2, `seuilFile` 5 et 2) | pic 60 req/s 2 min, vague 40/s 90 s, perte d'un pod | code 0 (seuils respectés) ; vague code 99 | Retour à 2 pods prêts 4 s après la perte (mesure par nombre de pods prêts) ; HPA 1→2, retour à 1 en 296 s ; limite de tir retirée puis **429 à la 11ᵉ requête** (rafale nominale 10, US-027 AC5). Vague en échec : son port-forward visait le pod supprimé par la perte (même artefact k3d que le tir 2) |
| 6 `2026-12-07T1342Z-k3d` (même cluster, entrée de `keda` refusée par défaut) | pic 60 req/s 2 min, vague 40/s 2 min, sans perte ni amorçage | code 0 ; vague code 0 | Contrôle 1→3 (file 13 au plus) : 2 consommateurs prêts 7 s après le franchissement (31 s après le début de la vague), retour à 1 37 s après le tir ; Interactions 1→2 (file 13 au plus) : 7 s (31 s), retour à 1 ; CPU ≥ 70 % → nouveau pod prêt 7 s ; retour à 1 en 300 s ; **429 à la 12ᵉ requête** après retrait de la limite de tir. Prouve que les HPA `keda-hpa-*` lisent leurs métriques (6443) et que KEDA joint son opérateur (9666) derrière le refus par défaut |

## Essais ciblés

| Essai | Résultat |
|---|---|
| Droits de l'identité `keda` sur le broker (US-026 AC5) | Longueur de file : 200. Publication : `403 ACCESS_REFUSED`. Lecture de messages, purge, définitions : 401. Témoin : `admin-canal` publie (`routed: false`) |
| Droits de l'opérateur KEDA sur les Secrets (majeure 1 de la revue) | `kubectl auth can-i get secrets --as=system:serviceaccount:keda:keda-operator` : `no` dans `place-de-marche`, `canal`, `identite` ; `yes` dans `keda` (Role `keda-operator-certs`). `helm template` : aucune règle `apiGroups: ["*"]` dans la `ClusterRole` `keda-operator`. Fonction X20 `droits-keda` jouée contre k3d : `ok` |
| Cluster Autoscaler hors AWS | Rendu Helm 9.61.0 avec `autoscaler-valeurs.yaml` ; `kubectl apply --dry-run=server` dans le namespace `autoscaler` (PSS `restricted`) : aucun avertissement ; politiques de `infra/k8s/autoscaler.yaml` passées à `tools/sortie-sans-imds.jq` : `true` |
| Budget d'interruption au drain (US-017 AC4) | Les deux nœuds portant les 2 pods de la Place de marché vidés en parallèle : le premier pod est évincé, le second **refusé 24 fois par le budget** pendant 2 min (`Cannot evict pod as it would violate the pod's disruption budget`), drain du second nœud en échec au délai, dernier pod jamais évincé. Le remplaçant n'est pas devenu prêt : le même drain a déplacé la base locale (`base-locale`, `emptyDir`, propre à k3d), perdue avec ses rôles. Sur AWS la base est RDS ; base locale restaurée par `up-flux.sh` |
| Double réservation (US-033 AC3) | `demo.sh --reservations` (Job éphémère, rôle de migration) : comptage des commandes d'un même article aux fenêtres de réservation chevauchantes : 0, code 0. Le tir local ne passe aucune commande : requête validée sur le schéma réel, preuve de l'AC à faire avec une réservation pendant le tir AWS |
| Répartition | 2 pods de la Place de marché sur 2 nœuds distincts, budget « 1 interruption permise » au repos ; pods « non planifiables » seulement pendant le drain |
| Lint | `helm lint` vert (k3d et AWS) ; rendu AWS : 2 HPA, 2 PDB, 2 `ScaledObject` ; shellcheck 0.11.0 (`--severity=warning`) vert sur `demo.sh`, `up-flux.sh`, `jetons-vendeurs.sh`, `kubernetes.sh` ; Trivy : KEDA 2.21.0 écarté (6 à 7 HIGH corrigeables par image), 2.21.1 sans HIGH |

## Résultats par AC

| US | AC | Résultat local | Reste pour AWS |
|---|---|---|---|
| US-016 | AC1 | Seuils écrits avant tir, code 0 aux 4 tirs | Tir `--source poste` par l'ALB |
| US-016 | AC2 | Nouveau pod prêt en 0 à 9 s, 4 au plus (plafond local) | ≤ 90 s, ≤ 6, capacité |
| US-016 | AC3 | Retour à 2 en 32 à 70 s | ≤ 10 min |
| US-016 | AC4 | Non testable sur k3d : rendu, admission PSA et filtre IMDS prouvés | **Prouvé sur EKS le 2026-12-09** (59 s, 4 nœuds, retour à 3) ; R7 levé |
| US-016 | AC5, AC6 | Conformes | `status.sh` vert avant |
| US-016 | AC7 | Archives relues : ni jeton ni adresse (`<ip>`) | Relecture du HTML k6 AWS |
| US-017 | AC1, AC3 | Perte forcée : 0,00 % d'erreurs, remplaçant prêt en 5 s, reprise affichée | Mesure EKS |
| US-017 | AC2 | — | Inscrire I3 au relevé |
| US-017 | AC4 | Plancher 2, 2 nœuds, PDB refuse l'éviction du dernier pod | — |
| US-026 | AC1 | 2 consommateurs prêts au relevé où le seuil est franchi (≤ 7 s), 17 à 43 s après le début de la vague, 3 au plus (seuil 5 ; tir 6 : 7 s, 31 s) | Mesure EKS, `seuilFile` 5 |
| US-026 | AC2 | Retour à 1 après vidage + 60 s | — |
| US-026 | AC3 | p95 consultation 5 à 126 ms pendant la vague | Mesure EKS |
| US-026 | AC4, AC5 | Conformes | — |
| US-033 | AC1 | Code 0 | Comparaison à l'étalonnage de la session 3 (référence décidée) |
| US-033 | AC2 | 1→2 prêts au relevé où le seuil est franchi (≤ 7 s), puis retour à 1 après vidage (tir 4 : seuil local 1 ; tir 6 : `seuilFile` 2 du chart, 7 s) | Mesure EKS, `seuilFile` 2 |
| US-033 | AC3 | Requête exécutée, 0 ; aucune commande pendant le tir local | Réservation pendant le tir AWS |
| US-027 | AC5 | Tirs 5 et 6 : limite de tir retirée en fin de tir, 429 à la 11ᵉ puis 12ᵉ requête | Rejoué par `demo.sh` à chaque tir AWS (par l'ALB) |

## Session AWS 2 du 2026-12-09 (EKS)

Le contenu prévu en session 3 a été avancé en session 2 (session `20261209T1507Z`). Tir `2026-12-09T1632Z-aws` : profil `aws`, Job k6 dans le cluster (`source cluster`), nominal 30 req/s, pic 300 req/s, vague de 30 soumissions/s pendant 2 min (20 vendeurs de test), perte d'un pod. Archives : [evenements.md](../../mesures/charge/2026-12-09T1632Z-aws/evenements.md), `catalogue-resume.json`, `vague-resume.json`, `catalogue-rapport.html`, `suivi.csv`, 12 CSV Prometheus. Cluster Autoscaler : [evenements.md](../../mesures/charge/2026-12-09T1646Z-aws-autoscaler/evenements.md).

Correctifs nécessaires au tir, faits en séance ([PR #74](https://github.com/QVL-Collector/collector/pull/74)) : jeton admin de `jetons-vendeurs.sh` (60 s) renouvelé à chaque vendeur ; photo jointe aux articles d'amorçage (règles v4 d'US-020).

| US | AC | Mesure EKS | Attendu | Verdict |
|---|---|---|---|---|
| US-016 | AC1 | 89 808 requêtes, 203 req/s, p95 7,4 ms, 0 % d'erreurs, contrôles 100 %, code 0 | p95 < 500 ms, < 1 %, ≥ 99 % | Seuils respectés ; **tir depuis le poste par l'ALB (`--source poste`) à jouer** |
| US-016 | AC2 | CPU ≥ 70 % → nouveau pod prêt en 21 s ; 6 réplicas au plus | ≤ 90 s, ≤ 6 | Conforme |
| US-016 | AC3 | Retour à 2 réplicas 61 s après le tir | ≤ 10 min | Conforme |
| US-016 | AC4 | Nœud prêt 59 s après le premier pod en attente, 4 nœuds ; retour à 3 nœuds 251 s après le retrait du lest | ≤ 300 s, ≤ 4 | Conforme ; R7 levé |
| US-016 | AC5, AC6 | Suivi et paliers de `demo.sh`, archive complète | — | Conforme |
| US-016 | AC7 | Adresses masquées (`<ip>`) | Ni jeton ni adresse | Relecture MT7 de Martin à tracer |
| US-017 | AC1, AC3 | Pod supprimé de force à 5 pods prêts : 5 pods prêts de nouveau en 9 s ; 0 % d'erreurs sur la fenêtre | ≤ 60 s, < 1 % | Conforme |
| US-017 | AC2 | I3 = 0,00 % | Inscrit au relevé | À inscrire à la clôture du sprint |
| US-026 | AC1 | 2 consommateurs prêts au relevé du franchissement (61 s après le début de la vague), 2 au plus | ≤ 60 s, ≤ 3 | Conforme |
| US-026 | AC2 | Retour à 1, 4 s après la fin du tir | Après refroidissement | Conforme |
| US-026 | AC3 | p95 consultation 7,4 ms pendant la vague ; vague : 7 186 requêtes, p95 105 ms, 0 % d'erreurs, code 0 | < 500 ms | Conforme |
| US-026 | AC4 | 20 vendeurs de test, jetons obtenus juste avant la vague | — | Conforme |
| US-033 | AC1 | Code 0 (mêmes chiffres qu'US-016 AC1) | Comparaison au relevé | Étalonnage non joué : comparaison à faire |
| US-033 | AC2 | Interactions resté à 1 consommateur, seuil non franchi | ≤ 60 s puis retour à 1 | **Non observé**, à rejouer |
| US-033 | AC3 | `demo.sh --reservations` : 0 double réservation (sortie non archivée) | 0 | Conforme |
| US-027 | AC5 | Limite de tir retirée, 429 à la 38ᵉ requête | 429 | Conforme |

Place de marché 2 réplicas au repos, nœuds prêts 3 au plus pendant le tir, aucun pod non planifiable. Repos atteint 53 s après la fin du tir.

## Capacité EKS (t3.medium, 17 pods et ≈ 1 930 m CPU allouables par nœud)

Aux maxima AWS (Place de marché 6, front 3, Contrôle 3, Interactions 2, plus Keycloak, Transactions, canal, KEDA,
Flux, CoreDNS, contrôleur ALB…) : ≈ 30 pods hors DaemonSet et ≈ 3 120 m CPU demandés, contre 30 places et ≈ 3 610 m
sur 2 nœuds, moins Fluent Bit : aucune marge, pods non planifiables probables au pic ou au drain.
**Décision de Martin du 2026-12-07** : `noeuds_souhaites = 3` par défaut (`infra/ephemere/variables.tf`, plancher et taille
initiale ; plafond 4 inchangé), soit ≈ 5 790 m et 51 places ; `COUT_HORAIRE_USD` 0,34 → 0,38 (`tools/lib.sh`, garde-fous
US-005 et leurs tests alignés, ≈ 1,52 $ par session de 4 h). Le Cluster Autoscaler ajoute le 4ᵉ nœud si des pods restent
en attente (US-016 AC4).

## Seuils KEDA (décision de Martin du 2026-12-07)

`seuilFile` est le nombre de messages en file visé par consommateur. Valeurs du chart (AWS et k3d) : **Contrôle 5,
Interactions 2**. Justification par les mesures k3d : à 20 puis 40 soumissions/s, la file du Contrôle n'a pas dépassé 7
puis 13 messages (un consommateur traite presque au rythme d'arrivée) ; à 20, KEDA ne serait jamais monté (tir 1). À 5,
le Contrôle monte à 2 puis 3 consommateurs dès les premières secondes de la vague (tirs 3 et 4), sans oscillation grâce
à la stabilisation de 60 s. La file d'Interactions, alimentée seulement en aval des décisions du Contrôle, n'a pas
dépassé 4 : 2 garantit le franchissement pendant la vague (US-033 AC2) ; plafond 2 consommateurs, donc aucun risque
d'emballement. Les deux seuils restent bornés par les plafonds US-006 (3 et 3).

## Cluster Autoscaler (US-016 AC4, à prouver en session AWS 3)

| Élément | Valeur |
|---|---|
| Installation | `tools/up-flux.sh` (`installer_autoscaler`, AWS seulement), chart officiel `cluster-autoscaler` 9.61.0, namespace `autoscaler` (PSS `restricted`, refus par défaut, sortie DNS et 443 hors `169.254.0.0/16`, IMDS 80 pour le seul pod étiqueté) |
| Image | `registry.k8s.io/autoscaling/cluster-autoscaler:v1.35.3@sha256:d45370bc…` (mineure alignée sur EKS 1.35) |
| Identité AWS | `LabRole` du nœud par l'IMDS (aucun rôle créable dans le lab : ni IRSA ni Pod Identity, D03, D09) ; exception de `tools/sortie-sans-imds.jq` limitée au namespace `autoscaler` et aux étiquettes `app.kubernetes.io/name: cluster-autoscaler` + `collector/acces-aws: "true"` (5 cas de test ajoutés) |
| Node group | 3 au repos (plancher), 4 au plus ; étiquettes `k8s.io/cluster-autoscaler/enabled` et `k8s.io/cluster-autoscaler/collector` sur le groupe Auto Scaling (`aws_autoscaling_group_tag`), `terraform fmt` et `validate` verts |
| Réglages | `least-waste`, nœud inutile 2 min, délai après ajout 2 min, provision 5 min au plus ; pods à stockage local ou système non bloquants pour la réduction |
| Garde-fou de coût | `down.sh` retire le Cluster Autoscaler avant les releases ; `terraform destroy` et la planification G1 `eks:deleteNodegroup` suppriment le node group quelle que soit sa taille (`desired_size` ignoré par Terraform) |
| Preuves hors ligne | Rendu Helm (aucun Secret monté ni règle sur les Secrets, `secrets-autorises.txt` inchangé) ; `kubectl apply --dry-run=server` sur k3d : aucun avertissement PSA `restricted` ; politiques versionnées passées au filtre IMDS : `true` |
| Scénario | `demo.sh --autoscaler` : lest de pods `pause` (900 m chacun, un de plus que la place libre calculée sur les nœuds), délai du premier pod en attente au nœud supplémentaire prêt (≤ 300 s), puis retour à 3 nœuds après retrait du lest ; archive `docs/mesures/charge/<date>-aws-autoscaler/` |

Trivy 0.76.1 épinglé (`image --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed`) sur l'image retenue : **13
constats, tous dans des dépendances Go déjà corrigées en amont mais absentes de toute image 1.35 publiée** ; aucune
exception ajoutée. Conséquence : X20 `analyse-image` rouge tant que l'image tourne (le contrôle analyse les images hors
`kube-system`). Pour comparaison : 1.36.2 → 10 HIGH, 1.37.0 → 1 HIGH, mais hors de la mineure d'EKS 1.35.

| Paquet | Version | Constat | Sévérité | Corrigé en |
|---|---|---|---|---|
| google.golang.org/grpc | v1.75.0 | CVE-2026-33186 | CRITICAL | 1.79.3 |
| google.golang.org/grpc | v1.75.0 | CVE-2026-84304, CVE-2026-84445, GHSA-hrxh-6v49-42gf | HIGH | 1.82.1 à 1.83.2 |
| go.opentelemetry.io/otel/sdk | v1.37.0 | CVE-2026-24051, CVE-2026-39883 | HIGH | 1.40.0, 1.43.0 |
| golang.org/x/net | v0.56.0 | CVE-2026-39821, CVE-2026-78661, CVE-2026-78669 | HIGH | 0.57.0 à 0.62.0 |
| golang.org/x/crypto | v0.53.0 | CVE-2026-56854 | HIGH | 0.55.0 |
| golang.org/x/mod | v0.37.0 | CVE-2026-56864, CVE-2026-56865 | HIGH | 0.40.0 |
| golang.org/x/text | v0.39.0 | CVE-2026-56851 | HIGH | 0.41.0 |

Images KEDA épinglées (`2.21.1@sha256:d09d92c0…`, `747e376b…`, `5f4b0b0f…`) : mêmes images que l'étiquette analysée par
la revue (0 constat).

## Risques

| N° | Risque | Parade |
|---|---|---|
| R1 | Catalogue très léger (≈ 0,3 mCPU par requête) : 300 req/s risquent de ne pas franchir le seuil CPU ; RDS db.t3.micro peut saturer avant | Tir d'étalonnage court, `DEBIT_PIC` ajusté |
| R2 | ALB → NodePort `externalTrafficPolicy: Local` : un nœud sans pod prêt répond en erreur le temps du contrôle de santé de l'ALB | Perte jouée à ≥ 4 réplicas prêts (`SEUIL_PERTE`) |
| R3 | Le Contrôle absorbe la vague avec une file courte | `seuilFile` 5 pour la démonstration |
| R4 | KEDA installé par `up-flux.sh` (session du poste), pas par Flux restreint au namespace `collector` | Accepté (même statut que le canal) |
| R5 | Image k6 : 30 vulnérabilités signalées | Pod éphémère, namespace `charge` sans sortie hors application |
| R6 | Image du Cluster Autoscaler 1.35.3 : 13 vulnérabilités HIGH/CRITICAL corrigées en amont mais pas dans l'image publiée (voir ci-dessous) : X20 `analyse-image` rouge tant qu'elle tourne | Exceptions datées jusqu’au 23/12 dans `.trivyignore`, validées par Martin le 2026-12-07 ; revue Sécurité à l’audit J6 |
| R7 | ~~Droits AWS du `LabRole` pour le Cluster Autoscaler (`autoscaling:SetDesiredCapacity`, `TerminateInstanceInAutoScalingGroup`, `Describe*`) jamais vérifiés~~ | **Levé le 2026-12-09** : sous `LabRole` par l'IMDS, nœud ajouté en 59 s puis retiré (retour à 3 en 251 s), voir « Session AWS 2 » ; repli inutile |
| R8 | Limite de débit par réplica (écart V1) : le rejeu du 429 traverse jusqu'à 6 réplicas derrière l'ALB | 60 requêtes au plus, arrêt au premier 429 |

## Déroulé de la session AWS 3

1. Rien à surcharger : `noeuds_souhaites = 3` est la valeur par défaut. Décider de R6 avant `up.sh`.
2. `bash tools/up.sh --fin-lab HH:MM` (35 à 45 min, KEDA compris), puis `bash tools/status.sh` et le contrôle après déploiement.
3. Étalonnage : `DEBIT_PIC=300 PIC=1m bash tools/demo.sh --contexte collector --profil aws --perte aucune --sans-vague` (≈ 5 min). Ses mesures (p95, taux d'erreurs, débit) sont **la référence d'US-033 AC1** (aucune mesure du sprint 2 n'existe ; décision de Martin du 2026-12-07).
4. Tir principal : `bash tools/demo.sh --contexte collector --profil aws --perte pod` (≈ 8 min de tir + 10 min de repos au plus) ; une réservation faite à la main dans le navigateur pendant le tir (US-033 AC3).
5. US-016 AC1 à la lettre : `bash tools/demo.sh --contexte collector --profil aws --source poste --perte aucune --sans-vague` (≈ 8 min).
6. US-016 AC4 : `bash tools/demo.sh --contexte collector --autoscaler` (≈ 10 à 15 min : nœud prêt ≤ 5 min, retour à 3 après ≈ 4 à 6 min) ; vérifier avant dans le journal du pod `autoscaler/cluster-autoscaler` que le groupe est découvert (min 3, max 4) sans erreur d'accès AWS.
7. Facultatif : `--perte noeud` (≈ 15 min).
8. `bash tools/demo.sh --contexte collector --reservations` (≈ 1 min).
9. Relecture des archives (`docs/mesures/charge/`, MT7), relevé I3, puis `bash tools/down.sh`.

Durée estimée hors `up.sh`/`down.sh` : 1 h à 1 h 15.

## Anomalies corrigées pendant la préparation

- Script modifié pendant son exécution (bash lit au fil de l'eau) : bilan du tir 1 perdu.
- Sous-shell de la vague sorti par `errexit` avant d'écrire son code : `|| code=$?`.
- `grep | while` final en échec sous `pipefail` : boucle `for`.
- Pods `ContainerCreating` comptés « en attente » : seuls les pods `PodScheduled=False` sont comptés.
- `pollingInterval` et `cooldownPeriod` sans effet avec `min ≥ 1` (avertissements KEDA) : retirés, descente portée par la stabilisation du HPA.
- KEDA exclu des nœuds vidés par `demo.sh`, comme le canal, la base locale, Keycloak et le Job de tir.
- Masquage des numéros de compte AWS (12 chiffres, `lib.sh`) appliqué aux résumés k6 : il tronquait les décimales
  longues (`38.<compte>7`). `resume.js` arrondit au millième ; les résumés déjà archivés ont été réparés (valeurs
  concernées tronquées à l'entier).
- Délai KEDA mesuré depuis le début de la vague : mesuré désormais depuis le relevé où KEDA demande 2 consommateurs
  (lettre des AC), délai depuis la vague affiché entre parenthèses.
- Constat sans correctif : la disponibilité (`/disponibilite`) dépend de la base ; une base perdue rend tous les pods
  non prêts, et le budget bloque alors tout drain (comportement voulu, à connaître le jour d'un incident RDS).

## Verdict

Mécanismes conformes sur k3d, retours de revue traités (tirs 5 et 6). Décisions de Martin du 2026-12-07 appliquées. Restent : les mesures AWS de la session 3, US-016 AC4 (Cluster Autoscaler) et l'arbitrage de R6 (image du Cluster Autoscaler).

**Mise à jour du 2026-12-09 (session AWS 2)** : mesures EKS conformes pour US-016 AC2 à AC6, US-017 AC1, AC3, AC4, US-026 AC1 à AC4, US-033 AC3 ; R7 levé. Restent : US-016 AC1 depuis le poste, US-016 AC7 (relecture), US-017 AC2 (I3 au relevé), US-033 AC1 (comparaison) et AC2 (Interactions).

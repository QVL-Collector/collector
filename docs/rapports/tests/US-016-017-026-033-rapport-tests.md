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
| Budget d'interruption `minAvailable: 1` (rendu seulement si plancher ≥ 2) | `templates/_aides.tpl` (`collector.pdb`) |
| Répartition : par nœud `DoNotSchedule` (`nodeTaintsPolicy: Honor`, `matchLabelKeys: pod-template-hash`), par zone `ScheduleAnyway` | `templates/_aides.tpl` (`collector.repartition`) |
| Arrêt propre : `preStop` 5 s, front `terminationGracePeriodSeconds: 15` ; sondes existantes conservées : démarrage et vie sur `/sante`, disponibilité sur `/disponibilite` (dépend de la base), front sur `/` | `templates/_aides.tpl` (`collector.arretPropre`) |
| `ScaledObject` KEDA sur la longueur de file (Contrôle 1→3, Interactions 1→2), authentification `ClusterTriggerAuthentication` `canal-supervision` lisant un Secret du seul namespace `keda` | `templates/_aides.tpl` (`collector.keda`), `infra/k8s/keda*.yaml`, `infra/canal/outils/kubernetes.sh` |
| KEDA 2.21.1 (chart Helm officiel, `restrict.secret`, sortie sans IMDS, PSS restricted) | `tools/up-flux.sh` (`installer_keda`), `infra/k8s/keda.yaml`, `infra/k8s/keda-valeurs.yaml` |
| Droits du compte `deployeur` de Flux : PDB et objets KEDA | `infra/flux/deployeur.yaml` |
| Tir k6 en Job (ou depuis le poste), seuils = AC | `tests/charge/catalogue.js`, `soumissions.js`, `resume.js`, `k8s/tir.yaml` |
| Vendeurs de test et jetons par le vrai flux code + PKCE | `tests/charge/jetons-vendeurs.sh` |
| Orchestration rejouable : paliers, perte d'un pod ou d'un nœud, vague, suivi 5 s, bilan par AC, archive | `tools/demo.sh` |

## Méthode

`tools/demo.sh --contexte k3d-collector-us016 --profil k3d` : amorçage du catalogue par des vendeurs de test, tir de
consultation en paliers (Job k6 dans le namespace `charge`), vague de soumissions depuis le poste pendant le pic,
perte au pic, suivi toutes les 5 s dans `suivi.csv`, attente du retour au repos, bilan dans `evenements.md`.
Surcharges locales par `helm upgrade` : Place de marché HPA 2→4 (plafond local, 4 agents), front 2→3, `seuilFile` 5
(Contrôle) puis 1 (Interactions, tir 4), `limiteDebit.tirAdresse` 127.0.0.1. Archives : `docs/mesures/charge/`.

## Tirs

| Tir | Paramètres | Consultation | Observé |
|---|---|---|---|
| 1 `2026-12-07T1043Z-k3d` | pic 60 req/s, vague 20/s 90 s, perte d'un pod | 12 736 requêtes, p95 5 ms, 0,00 % d'erreurs, code 0 | Remplaçant prêt en 5 s ; file du Contrôle 7 au plus (seuil 20) : pas de montée KEDA ; repos 287 s après le tir. Bilan absent de l'archive (script modifié pendant l'exécution, corrigé) |
| 2 `2026-12-07T1055Z-k3d` | pic 500 req/s, vague 40/s 90 s, drain d'un nœud | 102 206 requêtes, 340,7 req/s, p95 126 ms, 0,16 % d'erreurs (délais dépassés pendant le drain), code 0 | HPA 2→4, nouveau pod prêt 9 s après le seuil ; retour à 2 en 70 s ; nœud vidé en 11 s ; front ≥ 1 pod. Vague en échec : son port-forward visait un pod du nœud vidé (artefact k3d, sur AWS la vague passe par l'ALB) |
| 3 `2026-12-07T1105Z-k3d` | pic 100 req/s, vague 40/s 2 min, sans perte, `seuilFile` 5 | 20 936 requêtes, p95 7 ms, 0,00 % d'erreurs, code 0 ; vague code 0 | Place de marché 2→4 ; Contrôle 1→2 prêts 42 s après le début de la vague (file 6), retour à 1 après vidage + 60 s ; Interactions : file 2 au plus, pas de montée |
| 4 `2026-12-07T1119Z-k3d` | après restauration de la base, pic 60 req/s 2 min, vague 40/s 2 min, sans perte, `seuilFile` 5 (Contrôle) et 1 (Interactions) | 9 136 requêtes, p95 6 ms, 0,00 % d'erreurs, code 0 ; vague 9 600 requêtes, 0,00 % d'erreurs, code 0 | Contrôle 1→2 au relevé même où KEDA demande 2 (17 s après le début de la vague), 3 au plus, retour à 1 39 s après le tir ; Interactions : file 4 à 11:23:30, 2 consommateurs prêts au même relevé (pas du suivi ≈ 7 s), 107 s après le début de la vague car la file ne se remplit qu'en aval des décisions du Contrôle ; retour à 1 après vidage ; Place de marché revenue à 2 en 58 s |

## Essais ciblés

| Essai | Résultat |
|---|---|
| Droits de l'identité `keda` sur le broker (US-026 AC5) | Longueur de file : 200. Publication : `403 ACCESS_REFUSED`. Lecture de messages, purge, définitions : 401. Témoin : `admin-canal` publie (`routed: false`) |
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
| US-016 | AC4 | Non traité | Décision : Cluster Autoscaler ou repli D03 |
| US-016 | AC5, AC6 | Conformes | `status.sh` vert avant |
| US-016 | AC7 | Archives relues : ni jeton ni adresse (`<ip>`) | Relecture du HTML k6 AWS |
| US-017 | AC1, AC3 | Perte forcée : 0,00 % d'erreurs, remplaçant prêt en 5 s, reprise affichée | Mesure EKS |
| US-017 | AC2 | — | Inscrire I3 au relevé |
| US-017 | AC4 | Plancher 2, 2 nœuds, PDB refuse l'éviction du dernier pod | — |
| US-026 | AC1 | 2 consommateurs prêts au relevé où le seuil est franchi (< 7 s), 17 à 43 s après le début de la vague, 3 au plus (seuil 5) | Seuil à trancher |
| US-026 | AC2 | Retour à 1 après vidage + 60 s | — |
| US-026 | AC3 | p95 consultation 5 à 126 ms pendant la vague | Mesure EKS |
| US-026 | AC4, AC5 | Conformes | — |
| US-033 | AC1 | Code 0 | Référence sprint 2 inexistante (décision) |
| US-033 | AC2 | 1→2 prêts au relevé où le seuil est franchi (< 7 s), puis retour à 1 après vidage (seuil local 1) | Seuil à trancher : 20 jamais atteint en local |
| US-033 | AC3 | Requête exécutée, 0 ; aucune commande pendant le tir local | Réservation pendant le tir AWS |

## Capacité EKS (t3.medium, 17 pods et ≈ 1 930 m CPU allouables par nœud)

Aux maxima AWS (Place de marché 6, front 3, Contrôle 3, Interactions 2, plus Keycloak, Transactions, canal, KEDA,
Flux, CoreDNS, contrôleur ALB…) : ≈ 30 pods hors DaemonSet et ≈ 3 120 m CPU demandés, contre 30 places et ≈ 3 610 m
sur 2 nœuds, moins Fluent Bit : aucune marge, pods non planifiables probables au pic ou au drain.
Recommandation : `noeuds_souhaites = 3` (+1 t3.medium, 0,0416 $/h, ≈ +0,17 $ par session de 4 h ;
`COUT_HORAIRE_USD` 0,34 → ≈ 0,38). Variante sans coût : front max 3 → 2 et Contrôle max 3 → 2.

## Risques

| N° | Risque | Parade |
|---|---|---|
| R1 | Catalogue très léger (≈ 0,3 mCPU par requête) : 300 req/s risquent de ne pas franchir le seuil CPU ; RDS db.t3.micro peut saturer avant | Tir d'étalonnage court, `DEBIT_PIC` ajusté |
| R2 | ALB → NodePort `externalTrafficPolicy: Local` : un nœud sans pod prêt répond en erreur le temps du contrôle de santé de l'ALB | Perte jouée à ≥ 4 réplicas prêts (`SEUIL_PERTE`) |
| R3 | Le Contrôle absorbe la vague avec une file courte | `seuilFile` 5 pour la démonstration |
| R4 | KEDA installé par `up-flux.sh` (session du poste), pas par Flux restreint au namespace `collector` | Accepté (même statut que le canal) |
| R5 | Image k6 : 30 vulnérabilités signalées | Pod éphémère, namespace `charge` sans sortie hors application |

## Déroulé de la session AWS 3

1. `infra/ephemere/ephemere.auto.tfvars` : `noeuds_souhaites = 3` (si retenu).
2. `bash tools/up.sh --fin-lab HH:MM` (35 à 45 min, KEDA compris), puis `bash tools/status.sh` et le contrôle après déploiement.
3. Étalonnage : `DEBIT_PIC=300 PIC=1m bash tools/demo.sh --contexte collector --profil aws --perte aucune --sans-vague` (≈ 5 min).
4. Tir principal : `bash tools/demo.sh --contexte collector --profil aws --perte pod` (≈ 8 min de tir + 10 min de repos au plus) ; une réservation faite à la main dans le navigateur pendant le tir (US-033 AC3).
5. US-016 AC1 à la lettre : `bash tools/demo.sh --contexte collector --profil aws --source poste --perte aucune --sans-vague` (≈ 8 min).
6. Facultatif : `--perte noeud` (≈ 15 min).
7. `bash tools/demo.sh --contexte collector --reservations` (≈ 1 min).
8. Relecture des archives (`docs/mesures/charge/`, MT7), relevé I3, puis `bash tools/down.sh`.

Durée estimée hors `up.sh`/`down.sh` : 45 min à 1 h.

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

Mécanismes conformes sur k3d. Mesures AWS, US-016 AC4 et les décisions listées restent ouvertes.

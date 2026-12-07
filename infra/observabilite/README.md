# infra/observabilite — Métriques, alertes, tableaux de bord et collecte des journaux (D09, US-014, US-015)

Option C de [D09](../../docs/decisions/D09-observabilite.md) : Prometheus et Grafana dans le cluster pour les métriques et les alertes, Fluent Bit vers CloudWatch Logs pour les journaux et l'audit. Ni Alertmanager, ni node-exporter, ni Loki, ni Tempo. Installé par [tools/up-observabilite.sh](../../tools/up-observabilite.sh), appelé par `up.sh` **avant** `up-flux.sh` (les CRD des relevés et des règles précèdent les services) ; hors Flux, car la pile pose des objets de cluster (CRD, `ClusterRole`) que le compte `deployeur` n'a pas le droit de créer.

| Fichier | Rôle |
|---|---|
| `tiers/supervision.yaml` | Valeurs de `kube-prometheus-stack` 94.5.0 (release `supervision`, namespace `observabilite`) : images épinglées par empreinte, rétention 12 h sur `emptyDir` de 2 Gio, relevé et évaluation toutes les 15 s, API d'administration fermée, kube-state-metrics sans collecteur de Secrets ni de ConfigMaps (MO9), Grafana sans anonyme, sans inscription, sans greffon, mot de passe lu dans le Secret `grafana-admin` (MO4) ; Grafana sans sidecar, sans aucun `Role` ni jeton de compte de service monté : source Prometheus et tableaux provisionnés par fichiers montés (MO9) ; opérateur limité au namespace `observabilite` (`--namespaces`) ; Prometheus `v3.17.0-rc.0`, version candidate validée par Martin (seule corrigée) : repasser en stable à la sortie de 3.17.0 |
| `tiers/journaux.yaml` | Valeurs de `fluent-bit` 0.59.0 (release `journaux`, namespace `journaux`) : DaemonSet, namespaces de l'application seulement, `Mem_Buf_Limit` 5 Mo (MO8), métadonnées Kubernetes, masquage Lua, aiguillage de l'audit |
| `tiers/journaux-aws.yaml`, `tiers/journaux-k3d.yaml` | Sorties : CloudWatch Logs (`/collector/app`, `/collector/audit`, groupes jamais créés par Fluent Bit) ou sortie standard |
| `templates/releves.yaml` | `PodMonitor` des quatre services (port `metriques`, 9091) et du broker (15692 : `/metrics` et `/metrics/detailed` par file) |
| `templates/alertes.yaml` | `PrometheusRule` : files `.ecartes`, mises à l'écart, outbox, file du Contrôle, alarme du broker, 5xx, p95, cibles injoignables, HPA au maximum, redémarrages, OOMKill |
| `tableaux/*.json` | Tableaux Grafana versionnés, posés par `up-observabilite.sh` dans la ConfigMap `tableaux-collector`, montée dans Grafana (dossier Collector, fournisseur de fichiers) : Expérience utilisateur, Mise à l'échelle, Canal et outbox |
| `tests/alertes-test.yaml` | Tests `promtool` des règles, lancés par `bash tools/tests/alertes.sh` |
| [../k8s/observabilite.yaml](../k8s/observabilite.yaml) | Namespaces, refus par défaut et flux autorisés, appliqués avant les charts |

## Journaux (US-014)

```
/var/log/containers/*_<namespace de l'application>_*.log (CRI)
  → kubernetes : métadonnées (namespace, pod, conteneur) ; ligne JSON rangée sous `journal`
  → lua collector : masquage (seconde couche, MO3), `classe` = audit si `journal.audit` vaut true
                    (ou événement Keycloak), `origine` = namespace/pod
  → rewrite_tag : classe audit → étiquette audit.*
  → CloudWatch Logs : kube.* → /collector/app (7 j), audit.* → /collector/audit (30 j)
```

- **Origine de l'audit (MO2, AC6)** : le contenu de la ligne est rangé sous `journal`, jamais à la racine ; `kubernetes`, `origine`, `classe` et `groupe` sont posés par Fluent Bit après lecture du fichier du nœud. Le flux CloudWatch est nommé `<namespace>.<pod>` par les métadonnées : un pod de la Place de marché qui écrit `"service":"transactions","audit":true` est rangé sous `place-de-marche.<pod>`.
- **Masquage (MO3, AC5)** : valeur remplacée par `[masqué]`, dans toute chaîne de l'enregistrement : JWT, `Bearer`/`Basic`, `X-Amz-Signature`, `X-Amz-Credential`, `X-Amz-Security-Token`, mot de passe d'une URL de connexion, adresse email ; pour les clés `password`, `passwd`, `secret`, `token`, `authorization`, `credential`, `cookie` (insensible à la casse, clés composées comprises) : formes `clé=valeur`, `Clé: valeur` (structure Go imprimée par `%+v`), `"clé":"valeur"` (JSON dans un texte), et tout champ JSON dont la clé est sensible, à toute profondeur. Testé hors cluster par `bash tools/tests/masquage-journaux.sh`. Couvre ce que le gestionnaire `slog` ne voit pas : `panic`, texte brut, Keycloak, RabbitMQ.
- **IAM** : rôle du nœud `LabRole` par l'IMDSv2 (limite de sauts 2). Ni IRSA ni Pod Identity dans le lab (création de rôle interdite, D09) ; cible V1 : rôle dédié limité à `logs:CreateLogStream`, `logs:PutLogEvents` et `logs:DescribeLogStreams` sur les deux groupes, refus de `logs:Delete*` (MO10). Fluent Bit est le seul pod de la pile à joindre l'IMDS (étiquette `collector/acces-aws`, exception admise par `tools/sortie-sans-imds.jq`, MO1).
- **Requêtes enregistrées** dans Logs Insights (`infra/persistant/journaux.tf`) : parcours par identifiant de corrélation, décisions d'audit, messages écartés.
- **Exception PSS** : `journaux` est en `privileged` (hostPath `/var/log/containers` et `/var/log/pods` seuls, en lecture seule, interdit par `baseline`) ; Fluent Bit tourne en root pour lire les fichiers du runtime, sans capacité, système de fichiers en lecture seule.

- **Limite connue** : la base de positions `tail.db` est sur un `emptyDir`. Après un redémarrage du pod Fluent Bit (OOMKill, mise à jour), la lecture reprend en fin de fichier : les lignes écrites pendant l'arrêt ne sont pas collectées. Accepté pour le POC ; une collecte d'audit complète demanderait `Read_from_Head On` et une base sur un `hostPath` dédié.

## Métriques (US-015)

- Port `metriques` (9091) déclaré dans le chart de l'application, `ADRESSE_METRIQUES` posée ; ouvert au seul Prometheus (`entree-metriques`, MO5). Le broker ouvre 15692 au namespace `observabilite` (`infra/canal`, `metriques.namespaces`).
- `PodMonitor` plutôt que `ServiceMonitor` : les Services de l'API sont des NodePorts ; ajouter 9091 à ces Services l'aurait exposé sur les nœuds.
- Étiquette `service` = namespace du pod, posée au relevé.

| Alerte | Expression (résumé) | Délai |
|---|---|---|
| `CanalMessageEcarte` | messages d'une file `*.ecartes` > 0 | ≤ 30 s après le relevé |
| `CanalMiseALEcartParConsommateur` | `increase(canal_messages_ecartes_total[2m]) > 0` | ≤ 30 s |
| `OutboxNonPubliee` | `max(outbox_plus_ancien_non_publie_age_seconds) > 45` pendant 30 s | 1 min 30 au test, 1 min 45 au pire (relevé et évaluation toutes les 15 s), sous les 2 min de l'AC3 |
| `OutboxReleveAbsent` | relevé de l'outbox absent pendant 2 min | 2 min |
| `FileControleEnRetard` | `controle.demandes` prêts > 20 pendant 5 min | 5 min |
| `BrokerEnAlarme`, `TauxErreurs5xx` (> 1 %), `LatenceP95Elevee` (> 500 ms), `CibleDeReleveInjoignable`, `HpaAuMaximum`, `ConteneurRedemarre` | voir `templates/alertes.yaml` | |
| `ConteneurOOMKill` | dernière terminaison `OOMKilled` **et** redémarrage dans les 10 dernières minutes | retombe 10 min après le dernier redémarrage |

Les alertes sont visibles dans Grafana (Alerting, règles gérées par la source Prometheus, et panneau « Alertes actives » des tableaux) ; aucune notification externe (hors POC).

## Accès

```bash
kubectl --context <contexte> -n observabilite port-forward svc/supervision-grafana 3000:80
kubectl --context <contexte> -n observabilite get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d
```

Utilisateur `admin`, mot de passe tiré à chaque `up-observabilite.sh` (Grafana redémarré, base `emptyDir`, tableaux relus à chaque passage). Prometheus : `port-forward svc/supervision-prometheus 9090:9090`.

## Contrôles

```bash
bash tools/tests/alertes.sh
bash tools/tests/masquage-journaux.sh
helm lint infra/observabilite
bash tools/controle-observabilite.sh --contexte <contexte> --valeurs aws|k3d [--ecartes] [--correlation <uuid>]
bash tools/export-mesures.sh --contexte <contexte> --debut <AAAA-MM-JJTHH:MM:SSZ> [--fin ...]
```

## Empreinte

Mesurée au repos sur k3d (`kubectl top`, 2026-12-07), à confirmer sur EKS : Prometheus 231 Mio, Grafana 379 Mio (sans sidecar), kube-state-metrics 15 Mio, opérateur 17 Mio, Fluent Bit 6 Mio par nœud ; soit 4 pods plus un Fluent Bit par nœud (6 sur deux nœuds, D09). Demandes : ≈ 1 Gio. Grafana 13 dépasse 256 Mio au démarrage (OOMKill constaté) : limite à 512 Mio.

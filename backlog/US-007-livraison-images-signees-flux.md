# US-007 — Livraison continue : images signées et déploiement par Flux

| Champ | Valeur |
|---|---|
| Epic | E1 Chaîne de livraison |
| Statut | En cours : AC3, AC9 prouvés sur EKS le 2026-12-09 ; AC4 (refus d'une empreinte non signée) et AC5 (retour arrière) prouvés le 2026-12-11 ; AC1, AC2, AC6 à AC8 sans preuve consignée dans cette fiche |
| Sprint | 1 (J4), reportée au sprint 3 (session AWS 2, [sprint-3.md](sprints/sprint-3.md)) |
| Engagement | Ferme (ordre de coupe S1 n° 1 : repli sur le déploiement depuis le poste, signature conservée) |
| Estimation | 5 points |
| Dépend de | US-002, US-004 |
| Fonction(s) | DevOps |
| Service | Plateforme |
| Critères grille | C4, C8 |
| Exigences | ENF-22, ENF-29 |
| Branche | `feat/US-007-livraison-images-signees-flux` |

## Récit

En tant que Lead Developer, je veux qu'une fusion sur `main` produise une image unique, signée, publiée et déployée par empreinte sans que la CI ne touche AWS, afin de démontrer une livraison continue conforme au schéma CI/CD et réversible.

## Critères d'acceptation

### Fonctionnels

- **AC1** — Given une fusion sur `main`, When la CI de `main` s'exécute, Then chaque image modifiée est construite une seule fois, étiquetée `sha-<commit>`, analysée par Trivy, accompagnée d'un SBOM CycloneDX, poussée sur GHCR et signée par cosign sans clé ; `cosign verify` réussit dans le même job.
- **AC2** — Given les images publiées, When le job de publication se termine, Then leurs empreintes `sha256` sont écrites sur la branche `env/demo`, seul contenu de cette branche, par ce seul job.
- **AC3** — Given un `up`, When les Secrets sont créés, Then `up.sh` installe Flux (source-controller et helm-controller seulement, limités au namespace de l'application), qui applique la `HelmRelease` depuis `env/demo` ; `up.sh` attend la réconciliation puis lance les tests de fumée.
- **AC4** — Given une empreinte d'image non signée dans `env/demo`, When `up.sh` vérifie les signatures, Then le déploiement est refusé.
- **AC5** — Given une nouvelle version en échec à la réconciliation, When Flux applique la `HelmRelease`, Then la version précédente est restaurée automatiquement (retour arrière).
- **AC6** — Given Flux indisponible, When `tools/up.sh --sans-flux` s'exécute, Then le même chart est installé par `helm upgrade --install` avec les empreintes lues dans le même fichier de `env/demo` ; ce chemin est joué au moins une fois par sprint sur k3d.
- **AC7** — Given les paquets GHCR, When ils sont tirés depuis la NAT sans jeton, Then le tirage réussit (paquets publics).

### Non fonctionnels

- **AC8 (Sécurité)** — Given la CI, When ses secrets et ses journaux sont relus, Then elle ne contient aucun identifiant AWS ; seul le job de publication sur `main` a les droits d'écriture sur le registre et sur `env/demo`.
- **AC9 (Sécurité)** — Given le compte de service de Flux, When `kubectl auth can-i --list` est exécuté, Then ses droits se limitent aux namespaces applicatifs.

## Sécurité

| Exigence | Comment l'US la sert | AC |
|---|---|---|
| ES-32 | Image construite une fois, signée, vérifiée, promue par empreinte ; droits de publication restreints | AC1, AC2, AC4, AC8, AC9 |
| ES-05 | Analyse d'image et SBOM avant publication | AC1 |
| ES-06 | Aucun identifiant AWS dans la CI | AC8 |

Mesures : MS1, MP5, MP6, MP10, MI5.

## Tests attendus

| Type | Outil | Ce qui est prouvé | Fonction |
|---|---|---|---|
| Contrôle de pipeline | Fusion de démonstration, lecture de GHCR et de `env/demo` | AC1, AC2, AC7 | DevOps |
| Après déploiement | `flux get`, tests de fumée, retour arrière provoqué | AC3, AC5 | DevOps, Test |
| Sécurité négative | Empreinte non signée, `kubectl auth can-i` | AC4, AC9 | Test |
| Filet | `up.sh --sans-flux` sur k3d | AC6 | DevOps |

## Hors périmètre

- Revérification continue des signatures dans le cluster : V1 (écart documenté, architecture § 9.8). Les sources Flux sont épinglées sur la révision vérifiée ; une publication pendant la session est appliquée en relançant `tools/up-flux.sh`, qui revérifie (D10, mise en œuvre).
- Suspension de Flux pendant la soutenance : procédure de `presentation/demo-script.md`.

## Décisions liées

- [D10 — Forge git, CI/CD](../docs/decisions/D10-forge-ci-cd.md) (F1, R1, P2 avec P1 en filet)
- [D11 — IaC, allumage et extinction](../docs/decisions/D11-iac-allumage-cout.md)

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

### Session AWS 2 du 2026-12-09

Preuve : [flux-eks-2026-12-09.txt](../docs/mesures/US-007/flux-eks-2026-12-09.txt).

| AC | Résultat sur EKS |
|---|---|
| AC3 | Flux (source-controller, helm-controller) installé par `up.sh` ; sources `collector` et `env-demo` prêtes, `HelmRelease` `application` et `canal` réconciliées (`Helm upgrade succeeded`) |
| AC4 | Signatures cosign vérifiées par `up-flux.sh` avant déploiement pour les 6 images (Place de marché, Contrôle, Interactions, Transactions, front, Keycloak), épinglées par empreinte. Refus d'une empreinte non signée non provoqué sur EKS |
| AC9 | Compte `deployeur` : création de Deployment permise dans `collector`, `place-de-marche` et `controle`, refusée dans `kube-system` et `default` ; Secrets lisibles dans `collector` seul parmi ces namespaces ; aucun `ClusterRole` ; aucune liaison de cluster pour `collector` |

Correctifs trouvés pendant la session : valeurs de la release sans saut de ligne final ([PR #71](https://github.com/QVL-Collector/collector/pull/71)), `spec.ignore` qui écartait `deploy/demo/empreintes.yaml` ([PR #74](https://github.com/QVL-Collector/collector/pull/74)). Contrôle après déploiement : `helm-controller` v1.7.2 et `source-controller` v1.10.2 rouges à l'analyse Trivy (CVE-2026-136270, CVE-2026-140044, voir [US-004](US-004-environnement-aws-https.md)).

Reste : AC5 (retour arrière sur une version en échec), cas négatif d'AC4 sur EKS.

### Session AWS 3 du 2026-12-11

Preuves : [refus-non-signee-2026-12-11.txt](../docs/mesures/US-007/refus-non-signee-2026-12-11.txt), [retour-arriere-2026-12-11.txt](../docs/mesures/US-007/retour-arriere-2026-12-11.txt), [rulesets-env-demo-2026-12-11.txt](../docs/mesures/US-007/rulesets-env-demo-2026-12-11.txt).

| AC | Résultat |
|---|---|
| AC4 | Cas négatif : `env/demo` modifié pour Interactions avec une empreinte forgée (index de signatures cosign présent dans GHCR, jamais signé). `cosign verify` : « no signatures found » ; `up-flux.sh` : « AC4 : déploiement refusé, au moins une image n'est pas signée par le workflow de main » (code 1) ; les cinq autres images restent vérifiées ; application inchangée sur le cluster après le refus |
| AC5 | Version en échec publiée dans la `HelmRelease` (Contrôle sur une empreinte absente du registre, délai Helm 3 min) : mise à niveau en échec 218 s après la publication, retour arrière automatique par Flux au même instant (`Rollback to 7`, `RollbackSucceeded`) ; Contrôle revenu sur l'image précédente, disponible ; spec de la `HelmRelease` restaurée à l'identique |
| AC8 (relevé) | Rulesets posés sur `env/demo` : `protection-env-demo` (suppression et poussée forcée interdites) et `ecriture-env-demo` (création et mise à jour réservées à la clé de déploiement) ; environnement `publication` limité par politique de branche ; permissions par défaut des workflows en lecture |

Reste : consigner les preuves d'AC1, AC2, AC6 à AC8 (publication sur `main`, chemin `--sans-flux` sur k3d, tirage sans jeton, relecture des secrets de la CI).

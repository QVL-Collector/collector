# Support de soutenance — Collector.shop, POC

Plan diapo par diapo de la présentation individuelle. Démonstration : [demo-script.md](demo-script.md). Questions du jury : [faq-architecture.md](faq-architecture.md) et [faq-securite.md](faq-securite.md).

| Champ | Valeur |
|---|---|
| Format | 20 min de présentation + 15 min d'échange ([contexte-et-grille.md](../docs/00-cadrage/contexte-et-grille.md) § 2.5) |
| Durée visée | **19 min** : 13 min de diapos, 6 min de démonstration ; 1 min de marge |
| Grille | Individuelle, 10 critères C1 à C10, objectif 5/5 sur chacun (§ 4) |
| Règles de rédaction | Chaque chiffre renvoie à sa source dans `docs/mesures/` ou `docs/rapports/`. Résultats de la session AWS 3 (2026-12-11) reportés ; preuves archivées par la [PR #107](https://github.com/QVL-Collector/collector/pull/107). État de clôture du 2026-12-14 (session AWS 4, 33 US livrées) reporté ; preuves : [PR #117](https://github.com/QVL-Collector/collector/pull/117) |

## Plan calé sur la grille

Le jury est composé de spécialistes : le vocabulaire doit être précis ([contexte-et-grille.md](../docs/00-cadrage/contexte-et-grille.md) § 3.4). La forme du support n'est pas évaluée ; la lisibilité des schémas l'est (C10).

| # | Diapo | Durée | Fin à | Critères |
|---|---|---|---|---|
| 1 | Titre | 0:15 | 0:15 | C10 |
| 2 | Contexte et besoin | 0:45 | 1:00 | C3 |
| 3 | Fonctionnalité du POC et périmètre | 0:45 | 1:45 | C3, C2 |
| 4 | Architecture logique | 1:00 | 2:45 | C2 |
| 5 | Vue technique AWS | 0:45 | 3:30 | C2, C5 |
| 6 | Décisions clés et expérimentations | 1:00 | 4:30 | C1, C2 |
| 7 | Sécurité intégrée au POC | 1:00 | 5:30 | C8 |
| 8 | Audit de sécurité J6 et remédiation | 0:45 | 6:15 | C8 |
| 9 | CI/CD et chaîne d'approvisionnement | 1:00 | 7:15 | C4 |
| 10 | Processus de test | 0:45 | 8:00 | C7 |
| 11 | Infra AWS : allumage, extinction, garde-fous de coût | 0:30 | 8:30 | C5 |
| 12 | Observabilité | 0:30 | 9:00 | C5, C6 |
| 13 | **Démonstration** (tir de charge lancé en premier) | 6:00 | 15:00 | C3, C5, C10 |
| 14 | Charge et résilience : les chiffres | 0:45 | 15:45 | C5 |
| 15 | Indicateurs qualité et dette | 0:45 | 16:30 | C6 |
| 16 | Résultats par US | 0:30 | 17:00 | C3 |
| 17 | Compétences et formation | 0:30 | 17:30 | C9 |
| 18 | Limites et dettes assumées | 0:45 | 18:15 | C2, C8 |
| 19 | Suite (V1) et conclusion | 0:45 | 19:00 | C10 |

Le tir dure environ 7 min 30 (profil `aws` de `tools/demo.sh`, paliers 20 s, 1 min, 1 min, 4 min, 30 s, 30 s). Il est lancé au début de la diapo 13 : sa fin et son bilan tombent pendant la diapo 14.

---

## 1. Titre

- Collector.shop : POC de la mise en vente contrôlée, sur Amazon EKS.
- Bloc INFMAALSIA2V, « Superviser et assurer le développement des applications logicielles » ; rôle tenu : Lead Developer.
- Projet réalisé seul ; seule la grille individuelle s'applique.
- Fil rouge : chaque affirmation a sa preuve dans le dépôt.

Visuel : titre, URL de démonstration `https://collector.qvl-project.com`, lien du dépôt.
Source : [contexte-et-grille.md](../docs/00-cadrage/contexte-et-grille.md) § 1, § 2.5 ; [PILOTAGE.md](../docs/PILOTAGE.md) § 1.

## 2. Contexte et besoin

- Start-up de 5 ans, issue de l'événementiel, qui lance une place de marché d'objets de collection entre particuliers ; commission de 5 % par transaction.
- Enjeux de la direction : sécurité de premier plan (transactions financières), évolutivité (enchères, ventes en direct, bot avant-vente), internationalisation et accessibilité, outil de détection des fraudes.
- SI existant : bureautique Office 365, site vitrine WordPress, wifi partagé d'incubateur ; aucune application métier, aucun hébergement applicatif.
- Équipe IT neuve : un lead, deux développeurs confirmés, embauches envisagées.

Visuel : quatre pictogrammes (sécurité, évolutivité, international, fraude) ; une ligne « point de départ : rien ».
Source : [contexte-et-grille.md](../docs/00-cadrage/contexte-et-grille.md) § 2 ; [exigences.md](../docs/00-cadrage/exigences.md).

## 3. Fonctionnalité du POC et périmètre

- Fonctionnalité retenue : mise en vente d'un article avec **contrôle automatisé de publication** (« A enrichie ») ; c'est le cœur de la confiance, donc de la valeur.
- Parcours jamais coupé : soumission → contrôle → publication → consultation.
- Règles du contrôle : complétude, coordonnées personnelles (refus), prix incohérent et vendeur à risque (« à vérifier »), revalidation de toute modification, contrôle fermé par défaut.
- Quatre services déployés (option P2) : Place de marché, Contrôle de publication, Interactions (notification du vendeur), Transactions (réservation).
- Backlog : 33 US en trois sprints, chacune avec ses AC Given/When/Then.

Visuel : le parcours en cinq étapes, statuts de l'article (brouillon, en contrôle, publié, refusé, à vérifier).
Source : [D01](../docs/decisions/D01-fonctionnalite-poc.md) ; [D02](../docs/decisions/D02-decoupage-applicatif.md) ; [BACKLOG.md](../backlog/BACKLOG.md) § 3, § 5.

## 4. Architecture logique

- Quatre services propriétaires de leurs données : une base et deux rôles (migration, exécution) par service.
- Asynchrone par défaut : RabbitMQ, point à point pour le contrôle, diffusion de la « décision de publication » ; outbox côté émetteur, idempotence côté consommateur.
- Un seul appel synchrone : Transactions → Place de marché (« réserver »), deux jetons, port interne jamais routé.
- Contrats versionnés : OpenAPI par service, JSON Schema par message, un test par paire producteur-consommateur.
- Choix assumé contre la recommandation de l'architecture (monolithe modulaire) ; la complexité reste entre les services : bibliothèque standard Go, sans framework ni ORM.

Visuel : [schéma 01 — vue logique](../docs/architecture/schemas/01-vue-logique.md), rendu Mermaid ; [schéma 04 — flux de mise en vente](../docs/architecture/schemas/04-flux-mise-en-vente.md) en annexe.
Source : [architecture-technique.md](../docs/architecture/architecture-technique.md) § 5, § 6 ; [audit d'architecture](../docs/audits/audit-architecture-2026-12-09.md) § 1.

## 5. Vue technique AWS

- us-east-1, un VPC sur deux zones ; ALB et NAT seuls en sous-réseau public ; nœuds et RDS privés.
- EKS, node group géré t3.medium : 3 nœuds au repos, 4 au plus (Cluster Autoscaler).
- Mise à l'échelle par domaine : HPA sur la CPU (Place de marché et front, 2 à 6), KEDA sur la longueur de file (Contrôle 1 à 3, Interactions 1 à 2).
- RDS PostgreSQL recréée à chaque session ; photos ré-encodées dans un bucket S3 privé, lues par URL présignée.
- Exposition : Route 53, certificat ACM, ALB en liste blanche par hôte et chemin ; Keycloak sur `auth.` avec les seuls chemins OIDC.

Visuel : [schéma 02 — vue AWS](../docs/architecture/schemas/02-vue-aws.md) (capacité alignée sur le chart le 2026-12-09).
Source : [architecture-technique.md](../docs/architecture/architecture-technique.md) § 9.2, § 9.3 ; [D03](../docs/decisions/D03-hebergement-orchestration.md), [D07](../docs/decisions/D07-donnees.md), [D08](../docs/decisions/D08-exposition-tls-domaine.md).

## 6. Décisions clés et expérimentations

- 14 décisions tracées (options, avis sécurité et faisabilité, décision du Lead) ; quatre décisions de plateforme d'abord « candidates », puis confirmées par le bac à sable le 2026-11-20.
- XP01, orchestrateur : EKS retenu. Cluster et HTTPS en 16 à 17 min, remplaçant d'un pod prêt en 14 s sans erreur, coût ≈ 0,30 $/h.
- XP02, RabbitMQ dans l'orchestrateur : 1 000 messages sur 1 000, aucun manquant ; identités par service, 100 % des accès croisés refusés ; deux réserves corrigées (CPU du broker, remise en file).
- XP03, Keycloak + ALB + ACM + Route 53 : liste blanche, chemins interdits en 404, traversées et encodages refusés.
- Difficultés réelles consignées : lab arrêté avant l'heure, CRLF de `jq` sous Windows, sondes RabbitMQ coûteuses en CPU.

Visuel : tableau « décision → expérimentation → verdict → repli » (EKS / ECS Fargate, RabbitMQ / NATS, Keycloak / Cognito).
Source : [INDEX.md](../docs/decisions/INDEX.md) ; [XP01](../docs/experimentations/XP01-orchestrateur.md) (Résultats, G2, G6, G9) ; [XP02](../docs/experimentations/XP02-canal-rabbitmq.md) (XC1, XC2, XC9, verdict) ; [XP03](../docs/experimentations/XP03-identite-exposition.md) (XE4, verdict) ; mesures `docs/mesures/XP0*`.

## 7. Sécurité intégrée au POC

- Analyse de menaces à partir du besoin : 96 menaces, 5 critiques (fausse confirmation de paiement, IDOR, compte admin compromis, contournement par coordonnées, vendeur fraudeur) ; 38 exigences, dont 25 Must.
- Cinq bonnes pratiques démontrées (la grille en demande deux) : HTTPS, authentification et rôles (OIDC + PKCE, MFA admin), scan bloquant avec détection de secrets, filtrage des coordonnées, contrôle d'accès par propriété et par rôle.
- Cluster cloisonné : refus par défaut en entrée et en sortie, PSS « restricted », IMDS réservée aux seuls pods qui en ont besoin ; **163 contrôles verts, 0 rouge** sur EKS.
- Limitation de débit non contournable par `X-Forwarded-For` forgé : 429 constaté derrière l'ALB.
- TLS : TLS 1.0 et 1.1 refusés, HSTS posé par l'ALB.

Visuel : [schéma 05 — sécurité](../docs/architecture/schemas/05-securite.md) ; tableau des 5 BP avec leur preuve.
Source : [exigences-securite.md](../docs/securite/exigences-securite.md) Synthèse, § 4.12, § 6.1 ; `docs/mesures/US-006/cloisonnement-eks-2026-12-09.txt` (bilan) ; `docs/mesures/US-027/xff-forge-2026-12-09.txt` ; `docs/mesures/US-004/tls-20261209T1507Z.txt`.

## 8. Audit de sécurité J6 et remédiation

- Audit du 2026-12-09 : 0 critique, 0 élevée, 2 modérées, 5 faibles ; verdict GO ; `gitleaks` sur l'arbre : aucun secret.
- Remédiés depuis : exceptions Trivy limitées à leur image (SEC-J6-01, PR #81), politique de mot de passe, session de 8 h et URI locales retirées du realm (SEC-J6-03, SEC-J6-04, PR #84), bases du front épinglées par empreinte (SEC-J6-05, PR #85), Grafana monté et une exception retirée (PR #92) ; preuve CloudWatch des URL présignées (SEC-J6-06) faite en session AWS 3 : 0 occurrence dans `/collector/app` et `/collector/audit`, CSP limitée au bucket.
- Restent ouverts : validation Sécurité des exceptions non contrôlée par l'outil (SEC-J6-02), masquage trop large dans une preuve (SEC-J6-07).
- Règle de priorisation : V × I, Must avant Should ; le premier risque critique (paiement) est hors POC et devient la première action du plan.
- Plan de remédiation du parc du SI : 16 risques sur l'existant (4 critiques, tous liés à un compte : boîte Microsoft 365, administrateur Microsoft 365, WordPress, poste de développement) ; 12 actions à 30 jours pour moins de 500 €, l'authentification multifacteur partout en tête ; puis gestion des postes, RGPD et réaction aux incidents avant l'ouverture de la V1.

Visuel : registre SEC-J6-01 à 07 avec statut (ouvert / corrigé, PR).
Source : [audit-securite-2026-12-09.md](../docs/audits/audit-securite-2026-12-09.md) § 1, § 6 ; historique git (#81, #84, #85, #92) ; `docs/mesures/US-020/journaux-presignees-2026-12-11.txt` ; [exigences-securite.md](../docs/securite/exigences-securite.md) § 6.4, § 7.3 ; [plan-remediation-si.md](../docs/securite/plan-remediation-si.md) § 2, § 3.

## 9. CI/CD et chaîne d'approvisionnement

- Une vérification requise unique, `ci-ok`, qui agrège les jobs parallèles de la PR : secrets, lint et types, tests unitaires et d'intégration, dépendances et SAST (govulncheck, Trivy, Semgrep), IaC et chart, image, acceptation.
- Sur `main` seulement : build unique, Trivy bloquant, SBOM CycloneDX, push GHCR, **signature cosign sans clé** puis `cosign verify`.
- Déploiement GitOps : la CI écrit les empreintes sur `env/demo` ; Flux, dans le cluster, les tire. La CI ne touche jamais AWS.
- `up-flux.sh` revérifie chaque signature avant de créer les sources Flux, épinglées sur les commits vérifiés ; Flux limité au namespace `collector`, aucune liaison de cluster.
- Prouvé sur EKS le 2026-12-11 : empreinte non signée refusée avant tout déploiement, application inchangée ; version en échec annulée automatiquement par Flux (retour arrière 218 s après la publication).
- Validation humaine avant `main` : CI verte, revue de code, phrase de validation du Lead.

Visuel : [schéma 03 — livraison](../docs/architecture/schemas/03-livraison.md) et schéma de bout en bout de [cicd.md](../docs/processus/cicd.md) § 2.
Source : [cicd.md](../docs/processus/cicd.md) § 1 à § 3 ; [devsecops.md](../docs/processus/devsecops.md) ; `docs/mesures/US-007/flux-eks-2026-12-09.txt` ; refus d'une image non signée et retour arrière automatique : `docs/mesures/US-007/refus-non-signee-2026-12-11.txt`, `docs/mesures/US-007/retour-arriere-2026-12-11.txt`.

## 10. Processus de test

- 15 types de tests, chacun avec outil, sortie attendue et critère de réussite ; tests écrits à partir des AC, jamais du code.
- Verts en CI sur le POC : unitaires, intégration (testcontainers), contrat, acceptation API et navigateur (Playwright), sécurité négative ; accessibilité (axe-core) et parité i18n.
- Sur l'environnement : tests après déploiement (TLS, exposition), charge (k6), résilience (perte de pod).
- Parties prenantes et RACI nommés : Test, Back, Front, Sécurité, DevOps, Revue de code, Lead.
- Preuves : 29 rapports de test et 34 revues de code archivés.

Visuel : tableau type → outil → déclencheur → porte (extrait de [tests.md](../docs/processus/tests.md) § 2).
Source : [tests.md](../docs/processus/tests.md) § 2, § 3 ; [D13](../docs/decisions/D13-strategie-tests-charge.md) ; `docs/rapports/tests/`, `docs/rapports/revues/`.

## 11. Infra AWS : allumage, extinction, garde-fous de coût

- Rien ne tourne en continu : Terraform en deux couches (persistante une fois, éphémère à chaque session) ; `up.sh`, `down.sh`, `status.sh`.
- Mesuré : HTTPS 200 en 16 min (2026-11-20), puis en 24 min 42 s (2026-12-11) et 41 min (2026-12-14) avec l'observabilité et l'application complète par Flux ; extinction avec inventaire strict vide en 9, 14, 24 (après G1) et 18 min.
- Garde-fous : destruction programmée par EventBridge Scheduler avant la fin du lab (G1, armée le 2026-12-09, **déclenchée pour de bon** en fin de session 3 : ressources facturables supprimées sans `down`), réarmement par `--prolonger` (2026-12-14), inventaire bloquant, plafonds validés par l'IaC, arrêt à 70 % du budget (35 $ sur 50 $).
- Coût réel cumulé : 0,33 $ + 0,79 $ + 1,44 $ + 0,54 $ = **≈ 3,10 $** pour quatre sessions (495 min allumées), sur 50 $.

Visuel : frise d'une session (up, preuves, down) avec les durées de `sessions.csv`.
Source : [D11](../docs/decisions/D11-iac-allumage-cout.md) ; [tools/README.md](../tools/README.md) ; `docs/mesures/sessions.csv` ; `docs/mesures/US-004/up-2026-12-11.txt` ; `docs/mesures/couts.csv` ; `docs/mesures/US-005/armement-2026-12-09.txt`, `g1-declenchement-2026-12-11.txt`, `prolonger-2026-12-14.txt`.

## 12. Observabilité

- Métriques : Prometheus et Grafana dans le cluster ; tableaux de bord versionnés ; export CSV après chaque tir.
- Journaux et audit : Fluent Bit vers CloudWatch Logs, groupes applicatif (7 j) et audit (30 j) qui survivent à l'extinction ; origine de l'audit prise dans les métadonnées Kubernetes.
- Identifiant de corrélation propagé en HTTP et AMQP ; 9 valeurs piégées (jetons, signatures présignées, mots de passe) absentes des journaux.
- Alertes : file `.ecartes`, outbox non publiée, 5xx, p95, HPA au maximum.
- Limite : contexte de trace W3C journalisé, sans export de traces dans le POC.

- Incident provoqué le 2026-12-11 (Contrôle arrêté 165 s pendant une soumission) : parcours reconstitué dans CloudWatch par l'identifiant de corrélation, 8 événements, cause lue dans `controle.demande_relancee` ; décision dans le groupe d'audit.

Visuel : capture Grafana (pods, HPA, files) ; parcours d'un identifiant de corrélation dans CloudWatch (extrait de `incident-correlation-2026-12-11T135648Z.txt`).
Source : [D09](../docs/decisions/D09-observabilite.md) ; [architecture-technique.md](../docs/architecture/architecture-technique.md) § 9.6 ; `docs/mesures/US-014-015/observabilite-aws-2026-12-09.txt` ; `docs/mesures/US-014-015/alerte-ecartes-aws-2026-12-09.txt` ; `docs/mesures/US-014-015/incident-correlation-2026-12-11T135648Z.txt`.

## 13. Démonstration (6 min)

- Lancement du tir de charge en premier, puis parcours vendeur dans le navigateur pendant la montée.
- Refus « coordonnées détectées », correction, publication, consultation sans compte.
- Côté serveur : HPA de la Place de marché, KEDA du Contrôle sous la vague de soumissions, perte forcée d'un pod.

Visuel : deux fenêtres côte à côte, tableau de bord k6 et Grafana ; navigateur.
Source : scénario minuté et plan B dans [demo-script.md](demo-script.md).

## 14. Charge et résilience : les chiffres

Tir du 2026-12-09 sur EKS (source : dans le cluster), consultation + vague de soumissions + perte d'un pod :

| Mesure | Résultat 2026-12-09 | Seuil | Session 3 (tir depuis le poste) |
|---|---|---|---|
| Consultation | 89 808 requêtes, 203 req/s en moyenne, p95 7,42 ms, 0 % d'erreurs | p95 < 500 ms, erreurs < 1 % | 89 707 requêtes, 203,6 req/s en moyenne, p95 101,3 ms, 0 % d'erreurs |
| Vague de soumissions | 7 186 requêtes, p95 105 ms, 0 % d'erreurs | erreurs < 1 % | 7 198 requêtes, p95 108 ms, 0 % d'erreurs |
| HPA Place de marché | nouveau pod prêt 21 s après la cible CPU ; 2 → 6 réplicas ; retour à 2 en 61 s | ≤ 90 s ; ≤ 6 ; ≤ 10 min | nouveau pod prêt au relevé du franchissement (0 s) ; 2 → 6 réplicas ; retour à 2 en 103 s |
| KEDA Contrôle | 2 consommateurs dès le seuil franchi ; retour à 1 en 4 s | ≤ 60 s ; ≤ 3 | 2 consommateurs 20 s après le seuil ; retour à 1 56 s après la fin du tir |
| KEDA Interactions | non déclenché | ≤ 60 s ; ≤ 2 | 1 → 2 consommateurs dès le seuil franchi (67 s après le début de la vague), retour à 1 ; réserve : délai non isolé par la mesure dédiée |
| Perte d'un pod au pic | retour à 5 pods prêts en 9 s ; 0 % d'erreurs | ≤ 60 s ; < 1 % | retour à 5 pods prêts en 9 s ; 0 % d'erreurs |
| Cluster Autoscaler | nœud prêt 59 s après le premier pod en attente ; retour à 3 nœuds en 251 s | ≤ 300 s ; ≤ 4 nœuds | — |
| Double réservation pendant le tir | aucune (constat de session) | 0 | aucune : second acheteur refusé (409), 0 chevauchement en base |

- À dire : le p95 de 7 ms vient d'un générateur placé dans le cluster ; il prouve la mise à l'échelle, pas la latence vue d'un client. La latence vue d'un client est celle du tir depuis le poste, à travers l'ALB : p95 101 ms, près de cinq fois sous le seuil de 500 ms.
- Non-régression (US-033 AC1) : étalonnage sans vague ni perte, p95 9,13 ms, contre 7,42 ms au tir à quatre services du 2026-12-09 ; 0 % d'erreurs dans les deux cas.

Visuel : courbes `repliques_disponibles.csv` et `latence_p95_s.csv` ; rapport HTML k6.
Source : `docs/mesures/charge/2026-12-09T1632Z-aws/evenements.md`, `catalogue-resume.json`, `vague-resume.json`, `prometheus/` ; `docs/mesures/charge/2026-12-09T1646Z-aws-autoscaler/evenements.md` ; session 3 : `docs/mesures/charge/2026-12-11T1400Z-aws/` (tir depuis le poste), `docs/mesures/charge/2026-12-11T1420Z-aws/` (étalonnage), `docs/mesures/US-033/` ; [US-016](../backlog/US-016-montee-en-charge-catalogue.md), [US-017](../backlog/US-017-perte-instance-sous-charge.md), [US-026](../backlog/US-026-controle-echelle-file.md), [US-033](../backlog/US-033-non-regression-quatre-services.md).

## 15. Indicateurs qualité et dette

- Sept indicateurs, reliés aux objectifs de la grille : I1 AC couverts (fonctionnalité), I2 latence et mise à l'échelle (performance), I3 fiabilité sous perte d'instance, I4 couverture, I5 complexité et duplication (maintenabilité), I6 vulnérabilités et exceptions (sécurité), I7 livraison (DORA réduit).
- Mesuré : I2 et I3 sur EKS (diapo 14) ; I4 ponctuel (Place de marché 83,9 %, Contrôle `regles` 100 %, `canal` 61,4 %) ; I6 publié par la CI.
- Ce que la mesure a révélé, inscrit comme dette : relevé non automatisé (DT-01), porte de couverture « pas de baisse » inactive (DT-02), duplication et complexité front non outillées (DT-03), tests Vitest instables (DT-04), Transactions prouvé par le banc d'un autre service (DT-05).
- Règle : 20 % de chaque sprint réservés à la dette ; une dette remboursée garde sa ligne.
- Relevé du sprint 3 : [indicateurs-sprint-3.md](../docs/mesures/indicateurs-sprint-3.md), section « Session AWS 3 » comprise ; analyse de la dette : [analyse-dette.md](../docs/mesures/analyse-dette.md).

Visuel : tableau I1 à I7 (valeur, cible, état) ; liste DT-01 à DT-05.
Source : [D12](../docs/decisions/D12-indicateurs-qualite.md) ; [qualite-indicateurs.md](../docs/processus/qualite-indicateurs.md) ; [indicateurs-sprint-2.md](../docs/mesures/indicateurs-sprint-2.md) ; [sprint-3.md](../backlog/sprints/sprint-3.md) « Dette technique ».

## 16. Résultats par US

| Statut | Au 2026-12-10 | Après la session 3 (2026-12-11) | Clôture (2026-12-14) |
|---|---|---|---|
| Livrée | 17 : US-001 à 003, 011 à 013, 018, 019, 021, 023 à 025, 027 à 029, 031, 032 | 23 : les mêmes, plus US-004, 010, 014, 020, 022 et 033 (réserve sur AC2) | **33 sur 33**, validées par Martin |
| Livrée partiellement, AC restants | 5 : US-008, 009, 010, 022, 030 | 3 : US-008 (AC8, contrôle du realm en CI), 009 (AC5, OpenAPI en CI), 030 (AC7, réserver depuis Internet) | 0 : AC8 et AC5 prouvés en CI, AC7 sur EKS (session 4) |
| En cours | 11 : US-004 à 007, 014 à 017, 020, 026, 033 | 7 : US-006, 015, 017, 026 (tous les AC prouvés, validation de Martin attendue) ; US-005 (AC2 en démonstration, AC3), 007 (preuves d'AC1, AC2, AC6 à AC8 à consigner), 016 (relecture d'AC7 à tracer) | 0 : US-005 AC2 par G1 réel, AC3 en session 4 ; preuves d'US-007 consignées ; relecture d'US-016 AC7 faite |

- Vélocité : sprint 1, 31 points mergés sur 54 engagés ; sprint 2, 24 points livrés ; 41 points reportés au sprint 3 faute d'environnement AWS avant les verdicts du 2026-11-20, tous livrés à la clôture (sprint 3 : 60 points sur 60 ; backlog : 115 points).
- Le code des 33 US est mergé et chaque AC a sa preuve ; seule réserve : US-033 AC2 (délai seuil → second consommateur non isolé).

Visuel : barre empilée par statut ; chemin critique du backlog.
Source : [BACKLOG.md](../backlog/BACKLOG.md) § 3, § 4 ; statuts des fichiers `backlog/US-0*.md` ; [sprint-3.md](../backlog/sprints/sprint-3.md) ; [indicateurs-sprint-1.md](../docs/mesures/indicateurs-sprint-1.md), [indicateurs-sprint-2.md](../docs/mesures/indicateurs-sprint-2.md) (vélocité).

## 17. Compétences et formation

- Matrice des compétences de l'équipe (lead, deux confirmés) face à la stack retenue ; écarts priorisés.
- Écart n° 1 : Kubernetes et EKS, sans référent interne, conditionne le déploiement des quatre services.
- Action F1 « Kubernetes et Amazon EKS pour développeurs » : 3 jours (21 h, 60 % de pratique), 2 stagiaires, travaux pratiques sur un service Go de Collector.shop, évaluation par atelier panne (3 pannes sur 3 en moins de 45 min), ≈ 3 600 € HT.
- Action esquissée F2 (React) ; dispositifs continus (revue de code, binôme).

Visuel : matrice compétences × personnes ; fiche F1 en une ligne par rubrique.
Source : [competences-formation.md](../docs/processus/competences-formation.md) § 4 à § 8 ; [D04](../docs/decisions/D04-stack.md).

## 18. Limites et dettes assumées

- Contraintes du Learner Lab : identité d'exécution unique (`LabRole`) pour tous les pods, compensée par l'IMDS réservée par politique réseau ; sessions de 4 h au plus.
- Écarts POC → V1 bornés et documentés : trafic interne en clair dans le VPC, jetons en mémoire (BFF en V1), points uniques de défaillance (RDS Single-AZ, NAT, Keycloak, RabbitMQ), broker sans volume, sauvegardes non démontrées, pas de préproduction.
- Signature des images vérifiée par `up.sh`, pas encore par une admission dans le cluster ; événements Keycloak absents du groupe d'audit.
- Frontières de modules tenues par revue, pas par un contrôle automatique ; banc d'intégration multi-services logé dans la Place de marché (tests à `-timeout 25m`).
- Exceptions Trivy sur des images tierces sans version corrigée (Fluent Bit, RabbitMQ, contrôleurs Flux, prometheus-operator, k6, kube-state-metrics) : décidées le 2026-12-11 (PR #97, #101, #106), chacune limitée à son image, échéance commune le 2026-12-23 (DT-17) ; elles ont rendu vert le contrôle après déploiement d'US-004 (AC9).
- Plus aucun AC sans preuve depuis le 2026-12-14 ; réserve sur US-033 AC2. Dernier contrôle après déploiement sur AWS (session 4) rouge sur l'image Keycloak (CVE-2026-124024), corrigée ensuite par la PR #114 sans nouvelle session.

Visuel : tableau écart → cible V1 → décision.
Source : [architecture-technique.md](../docs/architecture/architecture-technique.md) § 9.8 ; [audit d'architecture](../docs/audits/audit-architecture-2026-12-09.md) § 2, § 4 ; [sprint-3.md](../backlog/sprints/sprint-3.md) ; [analyse-dette.md](../docs/mesures/analyse-dette.md) (DT-17) ; `.trivyignore`.

## 19. Suite (V1) et conclusion

- Sécurité : paiement et séquestre (risque critique n° 1), identité d'exécution par service, TLS interne, BFF, back-office sur une origine distincte.
- Évolutions sans réécriture : enchères, vente en direct, bot avant-vente, analyse des ventes, branchées comme nouveaux services ou abonnés ; outil de fraude branché sur le contrat v1 du Contrôle.
- Qualité : relevé automatique des indicateurs, porte de couverture, banc d'intégration dans son propre module.
- Message de fin : un POC qui valide découpage, canal, sécurité, hébergement et orchestration, avec ses preuves et ses limites écrites.

Visuel : feuille de route V1 en trois colonnes (sécurité, fonctionnel, qualité).
Source : [architecture-technique.md](../docs/architecture/architecture-technique.md) § 7, § 9.8 ; [exigences-securite.md](../docs/securite/exigences-securite.md) § 6.4 ; [audit d'architecture](../docs/audits/audit-architecture-2026-12-09.md) § 8.

---

## Annexes à garder sous la main (pas présentées)

| Sujet | Où |
|---|---|
| Exigences reformulées | [exigences.md](../docs/00-cadrage/exigences.md) |
| Flux détaillés (soumission, revalidation, réservation) | [architecture-technique.md](../docs/architecture/architecture-technique.md) § 4 ; [schéma 04](../docs/architecture/schemas/04-flux-mise-en-vente.md) |
| Cycle DevSecOps, gestion des vulnérabilités et des exceptions | [devsecops.md](../docs/processus/devsecops.md) |
| Registre `.trivyignore` et avis Sécurité | [audit-securite-2026-12-09.md](../docs/audits/audit-securite-2026-12-09.md) § 4, § 5 |
| Protocoles complets des expérimentations | [docs/experimentations/](../docs/experimentations/) |
| Rapports de test et revues | `docs/rapports/tests/`, `docs/rapports/revues/` |

## À faire avant la répétition

- [x] Reporter les résultats de la session 3 dans les emplacements `[session 3]` (diapos 8, 9, 11, 12, 14, 16), le 2026-12-11.
- [ ] Rendre les schémas Mermaid en images lisibles à 3 m (C10).
- [ ] Trancher la présentation des restes du dossier (diapo 18) : produits d'ici la soutenance, ou annoncés comme limites.
- [ ] Chronométrer deux répétitions complètes ; couper dans l'ordre 16, 12, 11 si la présentation dépasse 19 min 30.

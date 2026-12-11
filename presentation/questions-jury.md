# Questions probables du jury — réponses argumentées

15 min d'échange après la présentation. Le jury est composé de spécialistes : réponse courte, terme exact, preuve citée ; reconnaître une limite plutôt que la contourner ([contexte-et-grille.md](../docs/00-cadrage/contexte-et-grille.md) § 3.4).
Base : [audit d'architecture](../docs/audits/audit-architecture-2026-12-09.md) § 6, repris et complété ; [audit de sécurité](../docs/audits/audit-securite-2026-12-09.md) ; décisions D01 à D14.

Forme de chaque réponse : **réponse en une phrase**, puis l'argument, puis la preuve. `[session 3]` : à compléter avec les résultats du 2026-12-11.

## 1. Architecture

### Q1. « Quatre microservices pour un POC, ce n'est pas de la sur-architecture ? »

**Oui par rapport au seul besoin du POC, et c'est écrit.** L'architecture recommandait un monolithe modulaire avec le Contrôle extrait. J'ai retenu quatre services pour isoler la finance dès la V1 (Transactions), mettre à l'échelle par domaine (HPA sur la Place de marché, KEDA sur le Contrôle et Interactions) et montrer l'architecture cible ; le surcoût est accepté et tracé. La complexité est restée **entre** les services : bibliothèque standard Go, sans framework ni ORM, moins de 1 200 lignes pour trois des quatre services.
Preuve : [D02](../docs/decisions/D02-decoupage-applicatif.md) ; [INDEX.md](../docs/decisions/INDEX.md) ; audit d'architecture § 1 « Verdict simplicité ».

### Q2. « Une seule instance RDS : ce n'est pas une base par service. »

**Une base et deux rôles par service, dans une instance, pour le coût.** Chaque service a un rôle de migration et un rôle d'exécution ; un service ne peut pas lire la base d'un autre, et c'est testé dans les deux sens. Une instance par service multiplierait le coût sans changer l'isolation logique démontrée.
Preuve : [D07](../docs/decisions/D07-donnees.md) ; `reservation_bout_en_bout_test.go` (AC8, cité par l'audit d'architecture § 1) ; refus du `CREATE TABLE` au rôle d'exécution : `[session 3]` (`docs/mesures/US-009/`).

### Q3. « Votre appel synchrone couple deux services. »

**Un seul, justifié par l'atomicité de la disponibilité.** La réservation d'un objet unique doit être atomique : Transactions appelle « réserver » sur la Place de marché, qui fait une mise à jour conditionnelle. L'appel porte deux jetons (service et acheteur, revérifié), passe par un port interne jamais routé par l'ALB, et ses pannes sont décrites : Place de marché arrêtée, réservation refusée ; Transactions arrêté, rien d'autre n'est affecté.
Preuve : [architecture-technique.md](../docs/architecture/architecture-technique.md) § 4.3, § 6 règle 3 ; audit de sécurité § 3 « Délégation de la réservation » ; refus par politique réseau prouvé sur EKS (US-006 AC6).

### Q4. « RabbitMQ sans disque : vous perdez des messages ? »

**Le message peut être perdu, l'événement non.** L'outbox reste en base avec un rejeu borné ; un filet relance les articles restés « en contrôle » ; le contrôle est fermé par défaut, donc un article non contrôlé n'est jamais publié. Démontré par US-024 (Contrôle arrêté) et US-029 (Interactions arrêté, aucune notification perdue). Le broker sans volume est un écart déclaré, cible V1 : stockage persistant.
Preuve : [D05](../docs/decisions/D05-communication-interservice.md) ; `infra/application/templates/rejeu.yaml` ; [US-024](../docs/rapports/tests/US-024-rapport-tests.md), [US-029](../docs/rapports/tests/US-029-rapport-tests.md) ; architecture § 9.8.

### Q5. « Des files quorum sur un broker à une réplique, à quoi bon ? »

**Pas pour la réplication : pour la limite de livraisons et la mise à l'écart native.** Un message en échec part dans `.ecartes` après un nombre borné d'essais, sans bloquer les suivants ; une alerte le signale.
Preuve : audit d'architecture § 5 ; `infra/canal/broker/definitions/10-topologie.json` ; `docs/mesures/US-014-015/alerte-ecartes-aws-2026-12-09.txt`.

### Q6. « Les frontières de modules sont-elles vérifiées en CI ? »

**Non : elles sont tenues par revue et vérifiées par l'audit du 2026-12-09.** Le graphe `go list` montre que les paquets de domaine n'importent aucun adaptateur et que `annonces` ne dépend pas de `reservations`. Le document a été corrigé pour ne plus affirmer un contrôle automatique. Suite prévue : un script de 15 lignes dans `tools/ci/`, préféré à `depguard`.
Preuve : audit d'architecture I1 et § 1 ; [architecture-technique.md](../docs/architecture/architecture-technique.md) § 6 règle 2.

### Q7. « Le schéma dit une instance d'Interactions, j'en vois deux. »

**Le schéma a été aligné sur le chart le 2026-12-09** : Interactions par KEDA de 1 à 2, front par HPA de 2 à 6, nœuds de 3 à 4. Le chart fait foi.
Preuve : audit d'architecture I3 ; [schéma 02](../docs/architecture/schemas/02-vue-aws.md) (en-tête) ; PR #80.

### Q8. « Pourquoi EKS plutôt qu'ECS sur Fargate ? »

**EKS a passé tous les critères bloquants mesurés ; Fargate reste le repli documenté.** Critères : cluster et HTTPS en 16 à 17 min, remplaçant d'un pod en 14 s sans erreur, IMDS réservée par politique réseau, coût ≈ 0,30 $/h, la mise à l'échelle par domaine (HPA, KEDA) et le même chart de k3d à EKS, qui compense une complexité supérieure à ECS. À reconnaître : la colonne Fargate de XP01 n'a pas été mesurée ; la comparaison repose sur la complexité relevée (G10) et la règle de verdict fixée avant, pas sur un tir Fargate.
Preuve : [XP01](../docs/experimentations/XP01-orchestrateur.md) Résultats et Conclusion ; [D03](../docs/decisions/D03-hebergement-orchestration.md).

### Q9. « Pourquoi Keycloak et pas Cognito ? »

**Keycloak porte une vraie audience par service dans les jetons et impose le second facteur aux seuls admins**, à l'identique en local et sur AWS. Confirmé par XP03 ; Cognito est le repli.
Preuve : [D06](../docs/decisions/D06-authentification-autorisation.md) ; [XP03](../docs/experimentations/XP03-identite-exposition.md) verdict.

### Q10. « Pourquoi RabbitMQ et pas un service managé ? »

**Amazon MQ et MSK sont indisponibles dans le Learner Lab, et les files managées n'identifient pas chaque service sous `LabRole`.** RabbitMQ interdit à un service de créer une file, met à l'écart nativement, et XP02 a mesuré 100 % de refus sur les accès croisés.
Preuve : [D05](../docs/decisions/D05-communication-interservice.md) ; [XP02](../docs/experimentations/XP02-canal-rabbitmq.md) XC2, XC9.

### Q11. « Vous parlez d'OpenTelemetry : où sont vos traces ? »

**Il n'y a pas d'export de traces dans le POC.** Le contexte de trace W3C est propagé en HTTP et AMQP et recopié dans les journaux, avec l'identifiant de corrélation ; c'est ce qui permet de suivre un parcours dans CloudWatch. L'export est une cible V1. La documentation a été corrigée en ce sens.
Preuve : audit d'architecture m1 ; [architecture-technique.md](../docs/architecture/architecture-technique.md) § 9.6 ; parcours de corrélation dans CloudWatch : `[session 3]` (`docs/mesures/US-014-015/`).

### Q12. « Quels sont vos points uniques de défaillance ? »

**RDS Single-AZ, NAT unique, Keycloak, RabbitMQ et Transactions à une instance.** Assumés pour le coût du POC et listés avec leur cible V1. Ce qui est démontré : la disponibilité de la Place de marché sous perte d'un pod (9 s, 0 % d'erreurs) et le budget d'interruption qui empêche un drain de vider le service.
Preuve : architecture § 9.8 ; `docs/mesures/charge/2026-12-09T1632Z-aws/evenements.md` ; [US-017](../backlog/US-017-perte-instance-sous-charge.md) AC4.

## 2. Charge et disponibilité

### Q13. « Un p95 de 7 ms, ce n'est pas réaliste. »

**C'est exact : ce tir était lancé depuis le cluster.** Il mesure la mise à l'échelle (HPA, KEDA, perte de pod), pas la latence vue d'un client. D13 prévoit le tir depuis le poste à travers l'ALB : c'est l'objet de la session 3. Résultat depuis le poste : `[session 3]`.
Preuve : `docs/mesures/charge/2026-12-09T1632Z-aws/catalogue-resume.json` ; [D13](../docs/decisions/D13-strategie-tests-charge.md) ; [US-016](../backlog/US-016-montee-en-charge-catalogue.md) AC1 ; audit d'architecture § 6.

### Q14. « Pourquoi ne pas charger la réservation ? »

**Chaque réservation consomme un objet unique : la preuve est un test de concurrence, pas un tir.** Deux réservations simultanées du même article : une seule acceptée, l'autre reçoit 409 ; nouvel essai idempotent ; une seule réservation active par acheteur. Pendant le tir, aucune double réservation n'a été constatée en base.
Preuve : [US-031](../backlog/US-031-garanties-reservation.md) AC1 à AC3 ; [exigences-securite.md](../docs/securite/exigences-securite.md) § 7.2 ; US-033 AC3 (constat du 2026-12-09, sortie non archivée ; archive `[session 3]`).

### Q15. « Comment montrez-vous la montée en charge au niveau infrastructure ? »

**Trois mécanismes mesurés sur EKS** : HPA (nouveau pod prêt 21 s après la cible CPU, 2 → 6 réplicas, retour en 61 s), KEDA (Contrôle à 2 consommateurs dès le seuil), Cluster Autoscaler (nœud prêt en 59 s, retour à 3 nœuds en 251 s).
Preuve : `docs/mesures/charge/2026-12-09T1632Z-aws/evenements.md` ; `docs/mesures/charge/2026-12-09T1646Z-aws-autoscaler/evenements.md`.

### Q16. « KEDA sur Interactions ne s'est pas déclenché ? »

**Non, le 2026-12-09 : la file de décisions n'a pas franchi le seuil KEDA (2) pendant le tir.** Le mécanisme est prouvé sur k3d (2 consommateurs, retour à 1 après vidage). La session 3 provoque le franchissement par un verrou d'écriture de 90 s sur la table `notification`, et mesure le délai jusqu'au second consommateur. Résultat : `[session 3]`.
Preuve : `evenements.md` du tir (ligne « Interactions : … non observé ») ; [US-033](../backlog/US-033-non-regression-quatre-services.md) AC2 ; [session-aws-3.md](../docs/processus/session-aws-3.md) étape 7.

## 3. Sécurité

### Q17. « Tous vos pods partagent `LabRole` ? »

**Oui, c'est une contrainte du Learner Lab, déclarée.** Pas d'IRSA ni de création de rôle. Compensation : IMDS réservée par politique réseau aux seuls pods qui en ont besoin (Place de marché pour S3, Fluent Bit, Cluster Autoscaler), identités propres sur le canal et dans Keycloak, comptes de service sans lecture des Secrets. Cible V1 : une identité d'exécution par service.
Preuve : architecture § 9.2, § 9.8 ; [XP00](../docs/experimentations/XP00-sonde-compte.md) Résultats ; `docs/mesures/US-006/cloisonnement-eks-2026-12-09.txt` (163 ok, 0 ko).

### Q18. « Pourquoi des jetons dans le navigateur, sans BFF ? »

**Risque résiduel accepté pour le POC, borné.** Jetons d'accès de 5 min en mémoire, jamais en stockage ; rotation du jeton de rafraîchissement avec détection de réutilisation ; CSP stricte sur les scripts. Cible V1 : intermédiaire serveur à cookie `HttpOnly`.
Preuve : [D06](../docs/decisions/D06-authentification-autorisation.md) ; [exigences-securite.md](../docs/securite/exigences-securite.md) § 6.4 ; rejeu du jeton de rafraîchissement refusé : `[session 3]` (US-008 AC6).

### Q19. « Comment empêchez-vous un vendeur de modifier l'article d'un autre ? »

**Chaque route passe par l'authentification puis le rôle, et chaque requête d'objet filtre sur le propriétaire** (`vendeur_id = $2`, `acheteur_id = $2`). Tests négatifs : vendeur B sur l'article du vendeur A, vendeur sur la décision admin, anonyme sur un brouillon, identité d'acheteur forgée.
Preuve : audit de sécurité § 3 « IDOR et BFLA » ; [exigences-securite.md](../docs/securite/exigences-securite.md) § 6.1 BP5.

### Q20. « Vos exceptions Trivy ne masquent-elles pas des vulnérabilités ? »

**C'était le constat SEC-J6-01, corrigé** : chaque exception est désormais limitée aux images qu'elle vise. Chaque bloc porte composant, justification, mesure compensatoire, validation et échéance de 30 jours au plus. Reste ouvert : la validation Sécurité datée n'est pas encore contrôlée par l'outil (SEC-J6-02). Deux CVE d'images tierces sans version corrigée (glibc, busybox) attendent ma décision : tant qu'elles ne sont pas tranchées, le contrôle après déploiement d'US-004 (AC9) reste rouge et l'ALB n'est pas ouvert à Internet.
Preuve : audit de sécurité SEC-J6-01, SEC-J6-02, § 4, § 5 ; PR #81 ; [sprint-3.md](../backlog/sprints/sprint-3.md) « Décision ouverte ».

### Q21. « Vos images sont signées, mais qui vérifie la signature ? »

**`up-flux.sh` vérifie chaque empreinte avec `cosign verify` avant de créer les sources Flux**, avec l'identité du workflow de `main`, puis épingle Flux sur les commits vérifiés : la révision déployée est la révision vérifiée. Écart déclaré : pas de vérification continue par une admission dans le cluster (cible V1). Refus d'une image non signée : constaté hors AWS le 2026-12-09, rejoué en session 3.
Preuve : audit de sécurité § 3 « Chaîne d'approvisionnement » ; architecture § 9.8 ; `docs/mesures/US-007/flux-eks-2026-12-09.txt` ; `[session 3]` (`docs/mesures/US-007/refus-non-signee-*`).

### Q22. « Le trafic interne est en clair ? »

**Oui, dans le VPC : ALB vers nœuds, AMQP, « réserver ».** Il est confiné par les politiques réseau en refus par défaut, nœuds et base privés ; TLS imposé vers RDS ; TLS public par l'ALB (TLS 1.2 minimum). Cible V1 : TLS interne et TLS jusqu'aux cibles.
Preuve : architecture § 9.5, § 9.8 ; `docs/mesures/US-004/tls-20261209T1507Z.txt`.

### Q23. « Le paiement est votre premier risque critique, et il n'est pas dans le POC. »

**C'est exact et assumé** : sans prestataire, ni séquestre, ni notifications signées, le POC ne peut pas l'éprouver. L'isolement du périmètre financier n'est démontré que par la structure (Transactions séparé, ses données, son identité). C'est la première action du plan de remédiation.
Preuve : [exigences-securite.md](../docs/securite/exigences-securite.md) § 4.12, § 6, § 6.4.

### Q24. « Où est votre plan de remédiation sur le parc du SI ? »

**Point faible du dossier à reconnaître.** La méthode, l'échelle de risque, le format du plan et les entrées sont prêts : écarts hors POC (§ 6.4), registre de l'audit J6. Le plan lui-même, qui doit couvrir aussi le site vitrine WordPress, la messagerie et la bureautique, les postes et le wifi partagé de l'incubateur, est `[à produire avant la soutenance]`.
Preuve : [exigences-securite.md](../docs/securite/exigences-securite.md) § 1.3, § 7.3 ; [contexte-et-grille.md](../docs/00-cadrage/contexte-et-grille.md) § 6, point 1.

### Q25. « Un dépôt public pour une application qui porte des transactions ? »

**Choix pour le POC, pour lever les quotas de CI et de registre.** Compensations : `gitleaks` en pré-commit et en CI (aucun secret trouvé par l'audit), realm sans secret (emplacements `${...}`), résultats publiés limités à des compteurs, preuves masquées. Cible V1 : dépôt privé.
Preuve : [D10](../docs/decisions/D10-forge-ci-cd.md) ; audit de sécurité § 3 « Secrets » ; [exigences-securite.md](../docs/securite/exigences-securite.md) § 6.4.

### Q26. « Prometheus en version candidate en production ? »

**Choix tracé : c'était la seule version corrigée** au moment de l'épinglage ; à repasser en stable par empreinte dès la sortie de la 3.17.0. Prometheus n'est pas exposé (port-forward seulement).
Preuve : audit de sécurité § 3 « Faux positifs écartés » ; audit d'architecture § 4 ; [D09](../docs/decisions/D09-observabilite.md).

## 4. CI/CD, tests, qualité

### Q27. « Quels types de tests sont réellement exécutés ? »

**Cinq types verts en CI** : unitaires, intégration (testcontainers, PostgreSQL et RabbitMQ réels), contrat, acceptation (Playwright API et navigateur), sécurité négative ; plus accessibilité et parité i18n. Sur l'environnement : tests après déploiement, charge et résilience. La consigne en demande deux.
Preuve : [tests.md](../docs/processus/tests.md) § 2 ; `docs/rapports/tests/`.

### Q28. « Vos indicateurs sont-ils vraiment mesurés ? »

**Partiellement, et la mesure a produit des dettes tracées.** I2 et I3 sont mesurés sur EKS ; I4 ponctuellement ; I6 publié par la CI. Le relevé n'est pas encore automatisé (DT-01), la porte de couverture « pas de baisse » n'est pas active (DT-02), duplication et complexité front ne sont pas outillées (DT-03). Chaque dette a sa source, son impact et sa priorité ; 20 % de chaque sprint lui sont réservés.
Preuve : [indicateurs-sprint-2.md](../docs/mesures/indicateurs-sprint-2.md) ; [D12](../docs/decisions/D12-indicateurs-qualite.md) ; [BACKLOG.md](../backlog/BACKLOG.md) § 6 ; relevé du sprint 3 : `[à produire]`.

### Q29. « La CI de la Place de marché tourne avec un délai de 25 min ? »

**Cause identifiée : le banc d'intégration de tout le système vit dans la Place de marché** (43 fichiers, 14 458 lignes de tests) et compile les trois autres services. Il fonctionne ; le déplacer à J-2 était un risque inutile. Suite : un module `tests/integration` avec son propre job.
Preuve : audit d'architecture § 4 ; dette DT-05.

### Q30. « Des tests instables ? »

**Oui, trois tests Vitest dans la suite complète, inscrits en DT-04**, traités sur une branche dédiée avec un rapport. Un test instable n'est pas ignoré : il est tracé comme dette de fiabilité, prioritaire.
Preuve : [sprint-3.md](../backlog/sprints/sprint-3.md) « Dette technique » ; `docs/rapports/tests/tests-instables-rapport.md`.

### Q31. « Comment une modification arrive-t-elle en production ? »

**Branche par US, PR, `ci-ok` vert, test sur les AC, revue de code, validation du Lead, merge ; puis build unique, Trivy, SBOM, signature, empreintes sur `env/demo`, Flux tire.** La CI ne détient aucun identifiant AWS. Retour arrière : automatique par Helm via Flux sur échec de mise à niveau (`[session 3]`), sinon revert de `env/demo` ou déploiement depuis le poste.
Preuve : [cicd.md](../docs/processus/cicd.md) § 2 ; [PILOTAGE.md](../docs/PILOTAGE.md) § 3.3 ; [US-007](../backlog/US-007-livraison-images-signees-flux.md) AC5.

## 5. Pilotage, coût, compétences

### Q32. « Combien a coûté l'environnement ? »

**1,12 $ réels pour deux sessions (183 min allumées)**, sur un budget de 50 $ avec arrêt automatique à 70 %. Estimation : ≈ 0,38 $/h avec 3 nœuds. Session 3 : `[session 3]`.
Preuve : `docs/mesures/couts.csv` ; `docs/mesures/US-004/status-2026-12-09.txt` ; [D11](../docs/decisions/D11-iac-allumage-cout.md).

### Q33. « Que se passe-t-il si vous oubliez d'éteindre ? »

**Une destruction programmée par EventBridge Scheduler supprime node group, RDS, ALB et NAT 30 min avant la fin du lab, puis le cluster à 10 min**, sans dépendre du poste. Un `up` suivant est refusé tant que l'extinction précédente n'est pas confirmée par un inventaire vide.
Preuve : [tools/README.md](../tools/README.md) « Destruction programmée (G1) » ; `docs/mesures/US-005/armement-2026-12-09.txt`.

### Q34. « Pourquoi autant d'US encore "en cours" ? »

**Le code est mergé ; ce qui manque, ce sont des preuves sur AWS.** Les verdicts du bac à sable sont arrivés le 2026-11-20 au lieu du 2026-11-02 : 41 points dépendant d'AWS ont été reportés au sprint 3, puis joués en sessions groupées. Statuts après la session 3 : `[session 3]`.
Preuve : [sprint-3.md](../backlog/sprints/sprint-3.md) ; [BACKLOG.md](../backlog/BACKLOG.md) § 3 ; [D02](../docs/decisions/D02-decoupage-applicatif.md) « suivi ».

### Q35. « Pourquoi former l'équipe à Kubernetes plutôt qu'à autre chose ? »

**C'est l'écart le plus critique** : personne n'est autonome, sans référent interne, et il conditionne le déploiement des quatre services et la démonstration de disponibilité. Formation F1 de 3 jours, 60 % de pratique sur un service de Collector.shop, évaluée par un atelier panne et réinvestie dès le sprint 1.
Preuve : [competences-formation.md](../docs/processus/competences-formation.md) § 5, § 6.

### Q36. « Avec le recul, que changeriez-vous ? »

**Deux choses, tirées des constats du projet** : lancer l'expérimentation sur EKS plus tôt, car son retard a reporté 41 points ; outiller le relevé des indicateurs dès le sprint 1, car un relevé manuel n'a pas produit de série comparable.
Preuve : [sprint-3.md](../backlog/sprints/sprint-3.md) ; [indicateurs-sprint-2.md](../docs/mesures/indicateurs-sprint-2.md) « Analyse ».

## Pièges à éviter

- Ne pas présenter l'isolement du périmètre financier comme acquis : il est démontré par la structure seulement.
- Ne pas citer le p95 de 7 ms comme une latence client.
- Ne pas parler de traces distribuées exportées, ni de frontières de modules vérifiées en CI.
- Ne pas dire « Fargate a été comparé par la mesure ».
- Toujours citer le fichier de preuve ; si la preuve est attendue de la session 3, le dire.

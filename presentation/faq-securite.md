# FAQ sécurité — questions probables du jury

15 min d'échange après la présentation. Le jury est composé de spécialistes : réponse courte, terme exact, preuve citée ; reconnaître une limite plutôt que la contourner ([contexte-et-grille.md](../docs/00-cadrage/contexte-et-grille.md) § 3.4).
Base : [audit d'architecture](../docs/audits/audit-architecture-2026-12-09.md) § 6, repris et complété ; [audit de sécurité](../docs/audits/audit-securite-2026-12-09.md) ; décisions D01 à D14.

Forme de chaque réponse : **réponse en une phrase**, puis l'argument, puis la preuve. Résultats de la session AWS 3 du 2026-12-11 reportés.

Questions d'architecture, de charge, de CI/CD et de pilotage : [faq-architecture.md](faq-architecture.md). La numérotation Q1 à Q36 est commune aux deux fichiers.

## 1. Sécurité

### Q17. « Tous vos pods partagent `LabRole` ? »

**Oui, c'est une contrainte du Learner Lab, déclarée.** Pas d'IRSA ni de création de rôle. Compensation : IMDS réservée par politique réseau aux seuls pods qui en ont besoin (Place de marché pour S3, Fluent Bit, Cluster Autoscaler), identités propres sur le canal et dans Keycloak, comptes de service sans lecture des Secrets. Cible V1 : une identité d'exécution par service.
Preuve : architecture § 9.2, § 9.8 ; [XP00](../docs/experimentations/XP00-sonde-compte.md) Résultats ; `docs/mesures/US-006/cloisonnement-eks-2026-12-09.txt` (163 ok, 0 ko).

### Q18. « Pourquoi des jetons dans le navigateur, sans BFF ? »

**Risque résiduel accepté pour le POC, borné.** Jetons d'accès de 5 min en mémoire, jamais en stockage ; rotation du jeton de rafraîchissement avec détection de réutilisation ; CSP stricte sur les scripts. Cible V1 : intermédiaire serveur à cookie `HttpOnly`.
Preuve : [D06](../docs/decisions/D06-authentification-autorisation.md) ; [exigences-securite.md](../docs/securite/exigences-securite.md) § 6.4 ; rejeu du jeton de rafraîchissement refusé, 400 `invalid_grant` (US-008 AC6) : `docs/mesures/US-008/identite-api-2026-12-11.txt`.

### Q19. « Comment empêchez-vous un vendeur de modifier l'article d'un autre ? »

**Chaque route passe par l'authentification puis le rôle, et chaque requête d'objet filtre sur le propriétaire** (`vendeur_id = $2`, `acheteur_id = $2`). Tests négatifs : vendeur B sur l'article du vendeur A, vendeur sur la décision admin, anonyme sur un brouillon, identité d'acheteur forgée.
Preuve : audit de sécurité § 3 « IDOR et BFLA » ; [exigences-securite.md](../docs/securite/exigences-securite.md) § 6.1 BP5.

### Q20. « Vos exceptions Trivy ne masquent-elles pas des vulnérabilités ? »

**C'était le constat SEC-J6-01, corrigé** : chaque exception est désormais limitée aux images qu'elle vise. Chaque bloc porte composant, justification, mesure compensatoire, validation et échéance de 30 jours au plus. Les failles des images tierces sans version reconstruite (glibc et busybox de Fluent Bit, RabbitMQ et des contrôleurs Flux, compress de prometheus-operator, musl de k6, grpc de kube-state-metrics) ont été acceptées par décision du 2026-12-11, chacune limitée à son image, jusqu'au 2026-12-23. Tant qu'elles n'étaient pas tranchées, le contrôle après déploiement d'US-004 (AC9) était rouge et l'ouverture de l'ALB refusée ; il est vert depuis. Reste ouvert : la validation Sécurité datée n'est pas encore contrôlée par l'outil (SEC-J6-02) ; l'échéance commune est suivie comme dette (DT-17).
Preuve : audit de sécurité SEC-J6-01, SEC-J6-02, § 4, § 5 ; PR #81, #97, #101, #106 ; `.trivyignore` ; `docs/mesures/US-004/controle-20261211T1309Z.txt` ; [analyse-dette.md](../docs/mesures/analyse-dette.md) DT-17.

### Q21. « Vos images sont signées, mais qui vérifie la signature ? »

**`up-flux.sh` vérifie chaque empreinte avec `cosign verify` avant de créer les sources Flux**, avec l'identité du workflow de `main`, puis épingle Flux sur les commits vérifiés : la révision déployée est la révision vérifiée. Écart déclaré : pas de vérification continue par une admission dans le cluster (cible V1). Refus d'une image non signée : prouvé sur EKS le 2026-12-11, avec une empreinte forgée d'Interactions : `cosign verify` sans signature, déploiement refusé, application inchangée.
Preuve : audit de sécurité § 3 « Chaîne d'approvisionnement » ; architecture § 9.8 ; `docs/mesures/US-007/flux-eks-2026-12-09.txt` ; `docs/mesures/US-007/refus-non-signee-2026-12-11.txt`.

### Q22. « Le trafic interne est en clair ? »

**Oui, dans le VPC : ALB vers nœuds, AMQP, « réserver ».** Il est confiné par les politiques réseau en refus par défaut, nœuds et base privés ; TLS imposé vers RDS ; TLS public par l'ALB (TLS 1.2 minimum). Cible V1 : TLS interne et TLS jusqu'aux cibles.
Preuve : architecture § 9.5, § 9.8 ; `docs/mesures/US-004/tls-20261209T1507Z.txt`.

### Q23. « Le paiement est votre premier risque critique, et il n'est pas dans le POC. »

**C'est exact et assumé** : sans prestataire, ni séquestre, ni notifications signées, le POC ne peut pas l'éprouver. L'isolement du périmètre financier n'est démontré que par la structure (Transactions séparé, ses données, son identité). C'est la première action du plan de remédiation.
Preuve : [exigences-securite.md](../docs/securite/exigences-securite.md) § 4.12, § 6, § 6.4.

### Q24. « Où est votre plan de remédiation sur le parc du SI ? »

**Dans `plan-remediation-si.md`, avec la même échelle V × I que l'analyse de menaces.** Inventaire des actifs du sujet (Microsoft 365, Exchange, Power BI, Adobe, portables Windows et Mac, wifi partagé, site WordPress, nom de domaine), 16 risques dont 4 critiques, tous liés à la prise d'un compte. D'où la priorité : authentification multifacteur partout, comptes d'administration séparés, mise à jour du WordPress, à 30 jours et pour moins de 500 € ; puis gestion des postes, sauvegardes, RGPD et réaction aux incidents avant l'ouverture. À reconnaître : l'état actuel du parc n'est pas décrit par le sujet, il est supposé et étiqueté comme hypothèse ; la première action est de le vérifier.
Preuve : [plan-remediation-si.md](../docs/securite/plan-remediation-si.md) § 1 à § 5 ; [exigences-securite.md](../docs/securite/exigences-securite.md) § 1.3, § 7.3 ; [contexte-et-grille.md](../docs/00-cadrage/contexte-et-grille.md) § 6, point 1.

### Q25. « Un dépôt public pour une application qui porte des transactions ? »

**Choix pour le POC, pour lever les quotas de CI et de registre.** Compensations : `gitleaks` en pré-commit et en CI (aucun secret trouvé par l'audit), realm sans secret (emplacements `${...}`), résultats publiés limités à des compteurs, preuves masquées. Cible V1 : dépôt privé.
Preuve : [D10](../docs/decisions/D10-forge-ci-cd.md) ; audit de sécurité § 3 « Secrets » ; [exigences-securite.md](../docs/securite/exigences-securite.md) § 6.4.

### Q26. « Prometheus en version candidate en production ? »

**Choix tracé : c'était la seule version corrigée** au moment de l'épinglage ; à repasser en stable par empreinte dès la sortie de la 3.17.0. Prometheus n'est pas exposé (port-forward seulement).
Preuve : audit de sécurité § 3 « Faux positifs écartés » ; audit d'architecture § 4 ; [D09](../docs/decisions/D09-observabilite.md).

## Pièges à éviter

- Ne pas présenter l'isolement du périmètre financier comme acquis : il est démontré par la structure seulement.
- Toujours citer le fichier de preuve ; si une preuve manque encore (contrôle du realm en CI, US-008 AC8), le dire.

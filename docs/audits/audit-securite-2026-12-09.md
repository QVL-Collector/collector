# Audit de sécurité — jalon J6 — 2026-12-09

Périmètre : `main` au commit `7ad8b29` (services Go, `libs/platform`, front `web/` et nginx, realm Keycloak, canal RabbitMQ, chart `infra/application`, `infra/k8s`, `infra/flux`, Terraform `infra/ephemere` et `infra/persistant`, CI `.github/workflows/ci.yml`, outils `tools/`), registre `.trivyignore`, deux exceptions proposées.
Référentiel : [exigences-securite.md](../securite/exigences-securite.md), [devsecops.md](../processus/devsecops.md) § 3, D06, D07, D09, D10.
Méthode : lecture du code et de la configuration, `gitleaks dir` sur l'arbre (aucun secret trouvé), relevé des versions amont publiées (pages de versions GitHub, consultées le 2026-12-09). Aucun appel AWS, aucun `kubectl`, rien n'a été modifié dans le code ni dans `.trivyignore`.

## 1. Synthèse

| Critique | Élevée | Modérée | Faible |
|---|---|---|---|
| 0 | 0 | 2 | 5 |

**Verdict : GO.** Aucune faille critique ni élevée sur le périmètre. Les deux constats modérés portent sur la chaîne d'approvisionnement (portée globale des exceptions Trivy, contrôle de validation non outillé). Ils ne bloquent pas la soutenance mais doivent être traités avant d'ajouter les deux nouvelles exceptions (§ 5).

## 2. Constats

### Modérée

**SEC-J6-01 — [A06 / A08 Chaîne d'approvisionnement] Les exceptions `.trivyignore` s'appliquent à toutes les images, pas au seul composant déclaré**
- Emplacement : `tools/ci/trivy.sh:30-33` (Trivy lancé dans `/depot` sans `--ignorefile` propre à la cible) ; `tools/ci/outils.yml:37` (`working_dir: /depot`) ; `tools/controle-apres-deploiement.sh:534`.
- Constat : Trivy lit par défaut `/depot/.trivyignore` pour chaque analyse (images de la CI, publication, contrôle après déploiement). Une exception justifiée pour une image tierce masque donc le même identifiant dans toutes les autres images. Exemples concrets : CVE-2026-107494 et CVE-2026-124709 (`libssl3`, déclarées pour Fluent Bit) seraient aussi ignorées dans le front (nginx alpine, `libssl3`) et dans Keycloak (UBI, OpenSSL) ; les CVE `golang.org/x/net` et stdlib déclarées pour kube-state-metrics et cluster-autoscaler seraient ignorées dans les images des quatre services Go. Le champ « composant » est documentaire, rien ne l'applique. Mesure qui réduit le risque pour les services Go : govulncheck bloque toute vulnérabilité atteignable quelle que soit `.trivyignore`. Rien de tel pour le front ni pour Keycloak.
- Impact : une vulnérabilité corrigeable dans une image de l'application peut passer la porte sans exception ni validation. Ce n'est pas exploitable directement : la faille porte sur le contrôle. CVSS indicatif 5,3.
- Correctif : passer au format `.trivyignore.yaml` (champ `statement`, `expired_at`, et `purls` ou `paths` limités au paquet du composant), ou faire porter par `trivy.sh image` un fichier d'exceptions propre à chaque image (`--ignorefile .trivy/<image>.ignore`) et laisser le fichier global aux règles de configuration (`AWS-*`, `KSV-*`). Adapter `verifier-exceptions.sh` au format retenu. Indispensable avant d'ajouter CVE-2026-136270 (glibc), car Keycloak embarque glibc.
- Qui : `@qvl-dev-ops` (outillage CI). Statut : ouvert.

**SEC-J6-02 — [A08 / gouvernance] La validation Sécurité des exceptions n'est pas contrôlée**
- Emplacement : `tools/ci/verifier-exceptions.sh:84` et `:116-118` (seule la présence du champ `validation` est vérifiée) ; `.trivyignore:18`, `:25` (« Sécurité à confirmer ») et les blocs `:32` à `:161` (« revue Sécurité à l'audit J6 »).
- Constat : la règle (devsecops.md § 3, en-tête de `.trivyignore:5`) exige « Fonction Sécurité, puis Martin ». Aucune des 13 entrées ne porte de validation Sécurité datée : la porte est verte quand même.
- Impact : on peut ajouter une exception sans la revue exigée. CVSS indicatif 4,0 (contrôle de processus).
- Correctif : exiger dans `verifier-exceptions.sh` un champ `validation` au format `Sécurité AAAA-MM-JJ, Martin AAAA-MM-JJ`, puis reporter dans `.trivyignore` les validations données au § 4 de ce rapport (Martin les applique, pas l'audit).
- Qui : `@qvl-dev-ops`. Statut : ouvert.

### Faible

**SEC-J6-03 — [A07 Identification] Realm sans politique de mot de passe, session maximale de 10 h au lieu de 8 h**
- Emplacement : `infra/identite/realm-collector.json:1-35` (aucune clé `passwordPolicy`) ; `infra/identite/realm-collector.json:23` (`"ssoSessionMaxLifespan": 36000`).
- Constat : ES-09 (Must) et MA13 exigent une politique de mot de passe et une liste de mots de passe interdits. MA11 fixe la session maximale à 8 h. Le realm de l'expérimentation (`sandbox/XP03-identite-exposition/realm/collector-realm.json:17` et `:28`) avait `28800` et `length(12) and notUsername and notEmail and passwordBlacklist(...)`. Ces réglages ont été perdus en passant au realm de production. Aucun test d'`infra/identite` ne les vérifie.
- Impact réel faible : l'inscription libre et la réinitialisation sont fermées, la console de compte n'est pas routée par l'ALB et les comptes ont des mots de passe aléatoires (MA10). Mais le code ne respecte pas une exigence Must que la documentation présente comme appliquée. CVSS indicatif 3,1.
- Correctif : remettre `passwordPolicy` (avec la liste de mots de passe interdits embarquée dans l'image) et `ssoSessionMaxLifespan: 28800`. Ajouter les deux valeurs au contrôle du realm (MA1).
- Qui : `@qvl-backend`. Statut : ouvert.

**SEC-J6-04 — [A05 Configuration] URI de redirection de développement dans le realm de production**
- Emplacement : `infra/identite/realm-collector.json:205-206`, `:210-211`, `:215`.
- Constat : `collector-web` accepte `https://collector.localhost/rappel` et `http://localhost:5173/rappel` dans l'image déployée sur AWS. Les URI restent exactes et PKCE S256 est obligatoire. Pour exploiter, il faudrait contrôler le port 5173 du poste de la victime : le risque est faible.
- Correctif : injecter les URI locales à l'import (emplacement `${...}`) ou garder un realm propre à chaque cible.
- Qui : `@qvl-backend`. Statut : ouvert.

**SEC-J6-05 — [A08 Chaîne d'approvisionnement] Images de base du front non épinglées par empreinte**
- Emplacement : `web/Dockerfile:1` (`node:24.23.0-alpine`), `web/Dockerfile:8` (`nginxinc/nginx-unprivileged:1.31.7-alpine`), `web/Dockerfile:10` (`apk upgrade`).
- Constat : c'est la seule image du dépôt qui ne fixe pas `@sha256:`. Toutes les autres images, de l'application comme tierces, sont épinglées. L'image finale reste analysée par Trivy, signée et déployée par empreinte, donc le risque reste limité à la reproductibilité de la construction.
- Correctif : épingler les deux bases par empreinte (Dependabot les met à jour) ; garder `apk upgrade` ou le retirer selon la politique de reconstruction.
- Qui : `@qvl-dev-frontend`. Statut : ouvert.

**SEC-J6-06 — [A09 Journalisation] Preuve manquante : URL présignées absentes de CloudWatch**
- Emplacement : `backlog/US-020-photo-securisee.md:96` (AC8 « non prouvé »).
- Constat : le code respecte la règle. `libs/platform/logging/mask.go:36` masque `X-Amz-Credential|Signature|Security-Token` dans les chaînes, les erreurs et les `Stringer`. `libs/platform/logging/middleware.go:22` journalise le motif de route, jamais l'URL. Le front reçoit le code OIDC en fragment (`web/src/auth/createUserManagerSettings.ts:13`), donc nginx ne le journalise pas. Les jetons restent en mémoire (`:14`). Il manque seulement la recherche dans CloudWatch, qui a échoué sur une erreur de commande.
- Correctif : rejouer à la prochaine session AWS `aws logs filter-log-events --log-group-name /collector/app --filter-pattern '"X-Amz-Signature"'`, puis la même recherche sur `/collector/audit` et `"eyJ"`, et archiver la sortie dans `docs/mesures/US-020/`.
- Qui : `@qvl-dev-ops`. Statut : ouvert (preuve).

**SEC-J6-07 — [Information] Masquage trop large dans une preuve**
- Emplacement : `docs/mesures/US-004/controle-20261209T1507Z.txt:45`. L'empreinte de `helm-controller` contient `<compte>` : le masquage du numéro de compte AWS a remplacé une suite de chiffres dans un `sha256`. La preuve ne permet plus de retrouver l'empreinte exacte. Ce n'est pas une fuite. Il faut limiter le masquage aux mots entiers (`\b<compte>\b`) dans l'outil de contrôle.
- Qui : `@qvl-dev-ops`. Statut : ouvert.

## 3. Surfaces vérifiées sans faille

- **Jetons** (`libs/platform/token/verifier.go`) : seul RS256 est accepté, avec une signature unique (`:148-158`). Sont vérifiés : `iss`, `aud`, `exp` et `sub` obligatoires, `typ=Bearer`, `azp` exact, une tolérance d'horloge de 30 s, la portée du jeton de service. L'en-tête `Authorization` n'est accepté qu'une fois (`middleware.go:261-271`).
- **Délégation de la réservation** (`token/delegation.go`) : le jeton du service Transactions (`azp`, `scope=reserver`) est vérifié, puis le jeton de l'acheteur est revérifié intégralement avec son rôle. L'acheteur est toujours le `sub`. Le port interne 8081 n'est jamais routé : règle de refus `*/interne/*` (`infra/ephemere/application.tf:98-125`), validation Terraform (`:57-62`) et NetworkPolicy `entree-reserver`.
- **IDOR et BFLA** : toutes les routes vendeur, acheteur et admin passent par `Authenticate` puis `RequireRole`. Chaque requête d'objet filtre sur le propriétaire : `vendeur_id = $2` (`stockage/postgres.go:36,112,149`, `stockage/photos.go:19,40`) et `acheteur_id = $2` (`transactions/.../postgres.go:27-33`). Les notifications sont filtrées par vendeur.
- **Injection SQL** : toutes les requêtes pgx sont paramétrées. Les seules concaténations assemblent des constantes, aucune ne contient d'entrée.
- **Photos** : `MaxBytesReader`, contrôle de la signature JPEG/PNG, plafond de pixels avant décodage, décodages simultanés bornés, ré-encodage. Les clés objet sont aléatoires (`rand.Text()`). Les URL présignées sont limitées dans le temps.
- **Limitation de débit** : l'adresse vient de la dernière entrée `X-Forwarded-For` (l'ALB est en mode `append`, `alb.tf:8`), l'entrée falsifiable en tête est ignorée (cf. preuve US-027).
- **En-têtes** : la CSP des API est `default-src 'none'`. La CSP du front est stricte (`script-src 'self'`, `frame-ancestors 'none'`, `object-src 'none'`), avec `style-src 'unsafe-inline'` requis par MUI, risque résiduel accepté par D06. La HSTS est posée par l'ALB. Aucun CORS ouvert.
- **Exposition** : l'ALB fonctionne en liste blanche par hôte et chemin. Pour Keycloak, seuls les chemins `realms/collector` OIDC, `login-actions` et `resources` sont exposés : ni console ni realm `master`. Les chemins avec `..` ou des encodages suspects sont refusés. L'admission refuse les `LoadBalancer` et les NodePort hors liste.
- **K8s** : les pods sont `runAsNonRoot`, `readOnlyRootFilesystem`, `drop ALL`, `seccomp RuntimeDefault`, sans jeton de compte de service (imposé par `collector-jeton-compte-service`). Chaque namespace est en refus par défaut. L'IMDS n'est ouverte qu'aux pods étiquetés `collector/acces-aws`. RabbitMQ n'écoute 5672 que pour les trois clients, 15672 pour KEDA seul et 15692 pour Prometheus ; l'utilisateur `guest` est limité à la boucle locale.
- **RBAC Flux** (`infra/flux/deployeur.yaml`) : uniquement des `RoleBinding` par namespace. L'usurpation est limitée au compte `deployeur` et le compte n'a pas accès aux Secrets hors de `collector`. KSV-0056 est justifiée (§ 4). Seul pouvoir résiduel, inhérent au GitOps : créer un Deployment dans un namespace applicatif permet de monter les Secrets de ce namespace.
- **Chaîne d'approvisionnement** : les actions sont épinglées par SHA. Les permissions du workflow sont `{}` par défaut. L'écriture GHCR et l'`id-token` sont réservés au job `publication` (environnement protégé, `main` seulement). La signature cosign est sans clé. `verify` et `verify-attestation` (SBOM CycloneDX) sont rejoués avec l'identité `ci.yml@refs/heads/main` (`tools/ci/publier.sh:82-86`). `tools/up-flux.sh:114-138` revérifie chaque empreinte avant de créer les sources Flux, puis les épingle sur les commits vérifiés (`:422`) : la révision déployée est bien la révision vérifiée. La vérification continue dans le cluster est un écart documenté (V1, architecture § 9.8).
- **Secrets** : `gitleaks dir` ne trouve aucun secret. Le realm ne contient que des emplacements `${...}`. La clé de déploiement `env/demo` est écrite en `umask 077` avec la clé d'hôte GitHub épinglée.

### Faux positifs écartés
- **Concaténations SQL** (`photos.go:16-42`) : des constantes seulement, pas d'injection.
- **`logRefusal` journalise la cause d'un refus de jeton** (`middleware.go:254`) : les erreurs jwx ne contiennent pas le jeton, et `maskSecrets` masquerait de toute façon un `eyJ…`.
- **Prometheus `v3.17.0-rc.0`** (`supervision.yaml:104`) : version candidate retenue par décision de Martin (D09:286). La `rc.1` est sortie le 2026-12-08 et la 3.17.0 finale n'est pas encore publiée. À suivre, ce n'est pas une faille.

## 4. Revue du registre `.trivyignore` (13 blocs, 31 identifiants)

Format : chaque bloc contient bien `composant`, `justification`, `mesure`, `validation`, `creee` et des lignes `exp:`. Aucune échéance ne dépasse 30 jours après `creee`.

**Échues ou expirant avant le 2026-12-15 : aucune.** Les premières échéances tombent le 2026-12-20 (AWS-0053, AWS-0040). Toutes les autres tombent le 2026-12-23. À noter : les deux premières échéanceront le lendemain d'une démonstration éventuelle, mais après la soutenance du 2026-12-11.

**Sans validation Sécurité explicite : les 13 blocs.** `AWS-0053` et `AWS-0040` portent « Sécurité à confirmer ». Les 11 autres portent « revue Sécurité à l'audit J6 ». L'avis de cet audit pour chacun suit.

| Bloc (ligne) | Identifiants | Échéance | Version corrigée disponible au 2026-12-09 | Avis Sécurité J6 |
|---|---|---|---|---|
| ALB public (`:15-20`) | AWS-0053 | 12-20 | Sans objet (choix d'architecture) | **Favorable**. Le /32 hors démonstration et la précondition Terraform `alb_ouvert` sont vérifiés dans `alb.tf` et `locals.tf:16`. Encore nécessaire. |
| API EKS publique (`:22-27`) | AWS-0040 | 12-20 | Sans objet | **Favorable**. Accès limité au /32 et MX3 prouvé. Encore nécessaire. |
| ClusterRole deployeur (`:29-34`) | KSV-0056 | 12-23 | Sans objet | **Favorable**. Vérifié : RoleBinding seuls, aucun ClusterRoleBinding (`up-flux.sh:413`). Encore nécessaire. |
| Keycloak 26.8.2, guava (`:36-41`) | CVE-2026-102554 | 12-23 | **Non**, 26.8.2 est la dernière version (2026-11-05) | **Favorable**. Console non routée, vérifié dans `application.tf:21-26`. Encore nécessaire. |
| Fluent Bit 5.2.1, libssl3t64 et libzstd1 (`:43-50`) | CVE-2026-107494, -124709, -124851 | 12-23 | **Non**, 5.2.1 est la dernière version (2026-11-25) | **Favorable sous réserve de SEC-J6-01** : ces identifiants masquent aussi `libssl3` dans le front et OpenSSL dans Keycloak. Encore nécessaire. |
| Grafana 13.3.2, openfga (`:52-57`) | CVE-2026-137181 | 12-23 | **Peut-être** : Grafana 13.3.3 et 13.4.0 sont sorties le 2026-12-08 | **Plus forcément nécessaire.** Analyser 13.3.3 avec Trivy : si openfga ≥ 1.23.0, monter la version et retirer l'exception. Sinon favorable jusqu'au 12-23. |
| kube-state-metrics v2.20.0 (`:59-71`) | 9 identifiants | 12-23 | **Pré-version seulement** (v2.21.0, 2026-12-09) | **Favorable** jusqu'à la sortie stable. Pas de pré-version pour la démonstration. Encore nécessaire. |
| cluster-autoscaler v1.35.3 (`:74-163`) | 13 identifiants, en 13 blocs identiques | 12-23 | **Non** pour 1.35.x (pas de 1.35.4). La 1.36.2 existe mais hors version EKS 1.35 | **Favorable**. Pod présent en session 3 seulement. Encore nécessaire. Simplification de forme : un seul bloc suffit (le format autorise plusieurs identifiants). |

Doublons : CVE-2026-56851, -56854, -78661, -78669, -84304 et -84445 sont déclarées à la fois pour kube-state-metrics et pour l'autoscaler. Le fichier est global (SEC-J6-01), donc la double déclaration n'a aucun effet technique. Elle montre seulement que la portée par composant n'existe que dans les commentaires.

## 5. Avis sur les deux exceptions proposées (non acceptées)

Limite de l'avis : la fiche NVD des deux CVE n'a pas pu être lue (page vide). Le vecteur exact et la fonction touchée restent à confirmer dans le rapport SARIF de Trivy avant la validation de Martin. L'avis ci-dessous s'appuie sur l'exposition réelle des composants, vérifiée dans le code.

**Préalable commun aux deux exceptions** : traiter d'abord SEC-J6-01, ou au minimum limiter chaque identifiant aux seules images concernées (`purls` ou fichier propre à l'image). Sans cela, ignorer CVE-2026-136270 (glibc) masquerait la même CVE dans Keycloak, qui embarque glibc et qui est exposé sur Internet.

### CVE-2026-136270 (glibc) : Fluent Bit 5.2.1 et RabbitMQ 4.3.8-management

**Fluent Bit : acceptable pour 14 jours (création 2026-12-09, `exp:2026-12-23`), avec des mesures compensatoires.**
- Aucune version reconstruite n'existe : la 5.2.1 est la dernière.
- Le pod n'a aucune entrée réseau (refus par défaut). Sa sortie se limite au DNS et aux ports 443 et 6443. Son système de fichiers racine est en lecture seule et les journaux sont montés en lecture seule.
- Point d'attention : Fluent Bit lit des contenus influencés par un attaquant. Par exemple, Keycloak journalise le nom d'utilisateur saisi lors d'un échec de connexion. Et Fluent Bit est le seul composant d'observabilité qui accède à l'IMDS, donc à LabRole (`journaux-aws.yaml:4-5`). Une exécution de code dans ce pod donnerait les droits du rôle du nœud.
- Mesures à inscrire dans le bloc :
  1. Exception limitée à l'image Fluent Bit (SEC-J6-01).
  2. Confirmer dans le SARIF que le paquet touché (`libc6`) n'est pas atteint par un chemin réseau entrant, puisqu'il n'y en a pas.
  3. Garder Fluent Bit éteint hors session AWS, comme aujourd'hui.
  4. Analyser de nouveau l'image chaque jour (cron CI existant) et la monter dès qu'une version est reconstruite.

**RabbitMQ : préférer une alternative à l'exception.**
- RabbitMQ 4.4.1 est publiée (2026-11-16, 4.4.0 avant elle). Première alternative : analyser `rabbitmq:4.4.1-management` avec Trivy. Si l'image est sur une glibc corrigée, monter la version (à tester : définitions importées, KEDA, contrats XP02) et ne pas créer d'exception.
- Seconde alternative : la variante `-management-alpine` (musl, sans glibc), à analyser elle aussi.
- Si aucune ne convient d'ici le 2026-12-11, une exception de 14 jours est acceptable. L'exposition est déjà très fermée : 5672 pour trois namespaces, 15672 pour KEDA seul, 15692 pour Prometheus, aucune sortie hors DNS, pas d'IMDS, pas de jeton de compte de service. Mêmes conditions que Fluent Bit (portée limitée à l'image, analyse quotidienne).

### CVE-2026-140044 (busybox) : Flux helm-controller v1.7.2 et source-controller v1.10.2

**Acceptable pour 14 jours (`exp:2026-12-23`), avec des mesures compensatoires.**
- Aucune version reconstruite : v1.7.2 et v1.10.2 sont les dernières (2026-11-20).
- La faille se situe dans busybox. Les contrôleurs n'exécutent que leur binaire Go et n'appellent pas busybox : le chemin vulnérable n'est pas atteint en fonctionnement normal.
- Les contrôleurs n'ont aucune entrée réseau, sauf `source-controller:9090` pour `helm-controller` seul. Leur sortie se limite au 443 et au 6443, IMDS exclue (`controleurs.yaml:45-87`). Les droits sont limités au namespace `collector` et l'usurpation au compte `deployeur`. Les sources sont épinglées sur des commits vérifiés.
- Mesures à inscrire :
  1. Exception limitée aux deux images Flux (SEC-J6-01).
  2. Flux présent seulement pendant les sessions AWS.
  3. Repli possible sans Flux (`up.sh --sans-flux`, filet P1) si une exploitation devenait crédible.
  4. Monter la version dès qu'une reconstruction est publiée.

**Écart à lever avant la validation** : le rapport US-014 (`docs/rapports/tests/US-014-rapport-tests.md:238`) indique que Fluent Bit est aussi touché par CVE-2026-140044. La proposition ne vise que les images Flux. Vérifier dans le SARIF : si Fluent Bit est concerné, l'ajouter au bloc Fluent Bit avec la même justification.

**Qui** : Martin valide ou refuse. Ensuite `@qvl-dev-ops` écrit les blocs (après SEC-J6-01) et teste RabbitMQ 4.4.1 et la variante alpine.

## 6. Registre de suivi

| ID | Constat | Sévérité | Qui | Statut | Revérifié |
|---|---|---|---|---|---|
| SEC-J6-01 | `.trivyignore` global à toutes les images | Modérée | `@qvl-dev-ops` | Ouvert | — |
| SEC-J6-02 | Validation Sécurité des exceptions non contrôlée | Modérée | `@qvl-dev-ops` | Ouvert | — |
| SEC-J6-03 | Realm : pas de politique de mot de passe, session de 10 h | Faible | `@qvl-backend` | Ouvert | — |
| SEC-J6-04 | URI de redirection locales dans le realm de production | Faible | `@qvl-backend` | Ouvert | — |
| SEC-J6-05 | Bases du front non épinglées par empreinte | Faible | `@qvl-dev-frontend` | Ouvert | — |
| SEC-J6-06 | Preuve US-020 AC8 (URL présignées dans CloudWatch) | Faible | `@qvl-dev-ops` | Ouvert (preuve) | — |
| SEC-J6-07 | Masquage trop large dans une preuve | Info | `@qvl-dev-ops` | Ouvert | — |

Fonction : Sécurité — 2026-12-09.

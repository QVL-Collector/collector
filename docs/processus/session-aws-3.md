# Session AWS 3 — déroulé des preuves restantes

Objectif : jouer chaque preuve restante du [sprint 3](../../backlog/sprints/sprint-3.md) par **une commande** qui archive sa sortie, sans rien improviser. Learner Lab, environ une heure utile une fois l'environnement allumé, `down.sh` terminé avant « End Lab ».

Toutes les commandes se lancent depuis la racine du dépôt, `main` à jour (`git pull`), avec `bash` (Git Bash ou PowerShell). Contexte kubectl explicite : `collector` (créé par `up.sh`). Script : [`tools/preuves-session-3.sh`](../../tools/README.md).

Chaque preuve écrit `docs/mesures/<US>/<nom>-<date>.txt` : en-tête (horodatage, contexte, commit), sortie complète, lignes `ok`/`ko` par AC, verdict final. Masquage à l'écriture (`masquer_preuve`) : identifiant de compte → `<compte>`, adresses privées et noms de nœuds `ip-10-…` → `<ip-privee>`, adresses publiques → `<ip>`, jetons, paramètres présignés, identifiants des URL de base, hôte RDS. Appels AWS : `--profile collector-lab`, région `us-east-1`, `MSYS_NO_PATHCONV=1` (cause de l'échec de la recherche CloudWatch de la session 2).

## Avant de commencer (5 min)

1. « Start Lab », noter l'heure de fin affichée par le compteur (`HH:MM`).
2. Identifiants du lab copiés dans le profil `collector-lab` (AWS Details), jamais dans le chat ni dans le dépôt.
3. Prérequis du poste : `k6 version` (v2.2.0 installé), Docker démarré (cosign par l'image épinglée), Node et npm (Playwright).
4. `git pull` sur `main`.

## Ordre d'exécution

| # | Commande | Preuve | Durée estimée | Archive |
|---|---|---|---|---|
| 1 | `bash tools/preuves-session-3.sh up --fin-lab HH:MM` | US-004 AC2 : HTTPS 200 en 45 min au plus, phases horodatées | 25 à 35 min (HTTPS 200 vers 16 à 20 min, puis contrôle après déploiement) | `US-004/up-<date>.txt` |
| 2 | `bash tools/preuves-session-3.sh amorcage --contexte collector` | US-010 AC3 : amorçage du jeu de démonstration joué deux fois, même jeu, sans doublon | 6 min | `US-010/amorcage-double-<date>.txt` |
| 3 | `bash tools/playwright-deploye.sh --url https://collector.qvl-project.com --dossier US-020` | Parcours navigateur sur le site déployé (PR #79) : catalogue et fiche, photo et CSP (US-020 AC8), en-têtes et consoles Keycloak en 404 (US-008 AC1, AC7, AC9), bascule FR/EN et axe-core (US-025). Exige le catalogue amorcé (étape 2) avec au moins un article publié avec photo ; sinon `--article-photo UUID` | 3 min | `US-020/playwright-<horodatage>/` |
| 4 | `bash tools/preuves-session-3.sh base --contexte collector` | US-009 AC10 : rôles de migration et d'exécution, `CREATE TABLE` refusé au rôle d'exécution, connexion sans TLS refusée par RDS, Job et Secret maître supprimés | 1 min | `US-009/roles-base-<date>.txt` |
| 5 | `bash tools/preuves-session-3.sh flux-refus --contexte collector` | US-007 AC4, cas négatif : empreinte non signée refusée par la vérification cosign, application inchangée | 2 min | `US-007/refus-non-signee-<date>.txt` |
| 6 | `bash tools/preuves-session-3.sh incident --contexte collector` | US-014 AC3 et AC4 : Contrôle arrêté pendant une soumission, parcours de l'identifiant de corrélation dans CloudWatch, relance et événement d'audit | 7 à 9 min | `US-014-015/incident-correlation-<date>.txt` |
| 7 | `bash tools/preuves-session-3.sh tir-poste --contexte collector` | US-016 AC1 (k6 du poste à travers l'ALB), US-033 AC2 (KEDA d'Interactions), US-033 AC3 (réservation pendant le tir puis contrôle en base), US-027 AC5 rejoué | 15 min | `US-016/tir-poste-<date>.txt`, `US-033/reservation-pendant-tir-<date>.txt`, `US-033/interactions-keda-<date>.txt`, `US-033/double-reservation-<date>.txt`, `charge/<horodatage>-aws/` |
| 8 | `bash tools/preuves-session-3.sh presignees --contexte collector` | US-020 AC8 : CSP limitée au bucket (remesure après #74), URL présignées émises puis cherchées dans `/collector/app` et `/collector/audit` sur toute la session : 0 attendu | 3 min | `US-020/journaux-presignees-<date>.txt` |
| 9 | `bash tools/preuves-session-3.sh flux-retour --contexte collector` | US-007 AC5 : version en échec (image inexistante du Contrôle) publiée dans la `HelmRelease`, retour arrière automatique chronométré, spec restaurée | 7 à 9 min | `US-007/retour-arriere-<date>.txt` |
| 10 | `bash tools/preuves-session-3.sh etalonnage --contexte collector` | US-033 AC1 : tir d'étalonnage (dans le cluster, sans vague ni perte), comparé au tir à quatre services de la session 2 aux mêmes seuils | 9 à 11 min | `US-033/etalonnage-<date>.txt`, `charge/<horodatage>-aws/` |
| 11 | `bash tools/down.sh` | US-004 AC4 (remesure), fin de session | 14 min, à lancer au plus tard à l'heure affichée par `up.sh` | `sessions.csv`, `couts.csv` |

Total après l'allumage : environ 55 min (étapes 2 à 10). **Ordre de coupe** si le temps manque : 10 (étalonnage), puis 9 (retour arrière), puis 8. Ne jamais entamer une étape qui finirait après l'heure limite de `down.sh`.

Contraintes d'ordre :

- 2 juste après `up` : le premier passage doit trouver un catalogue vide, et aucun tir ne doit avoir créé d'articles de même titre.
- 3 après 2 : Playwright a besoin d'un article publié avec photo.
- 7 avant 8 : la recherche d'URL présignées couvre alors le tir, l'incident et Playwright.
- 9 après 6 et 7 : le retour arrière redéploie le Contrôle.
- 4, 5 et 6 sont indépendants entre eux.

## Ce que fait chaque commande

- **up** : `up.sh` tel quel ; début et fin horodatés, phases de la session relues dans `sessions.csv`. Vert si la phase `https-200` vaut 45 min au plus. Un code non nul de `up.sh` dû au contrôle après déploiement (AC9, 4 images tierces) est noté, hors AC2.
- **amorcage** : relevé du catalogue public (total, identifiants, titres, empreinte des identifiants), `demo.sh --amorcage-seul` (adresse du tir posée, amorçage, limite nominale rétablie et rejouée), stabilisation, relevé ; deux fois. Vert si le second passage laisse le même jeu.
- **base** : Job `psql` éphémère dans `place-de-marche` (étiquette de migration, Secrets du service), `CREATE TABLE` dans une transaction annulée. Aucune URL de base affichée.
- **flux-refus** : `env/demo` relu, empreinte d'Interactions remplacée par l'index des signatures publié par cosign (artefact présent dans le dépôt GHCR, jamais signé ; `--image REF` pour une autre), `cosign verify` brut, puis `up-flux.sh --sans-flux --empreintes` sur un contexte fictif `k3d-…` : la vérification précède tout accès au cluster, un refus manqué échouerait sans rien déployer. Images déployées sur EKS relevées avant et après. Seule preuve déjà jouée hors AWS (2026-12-09, refus constaté).
- **flux-retour** : spec de la `HelmRelease application` sauvegardée, `images.controle` pointé sur une empreinte inexistante et délai Helm réduit à 3 min ; échec de la mise à niveau puis « Rollback to N » relevés dans `helm history`, Contrôle revenu sur l'image saine ; spec restaurée à l'identique, même en cas d'interruption.
- **incident** : un vendeur de test ; Contrôle mis en pause par KEDA (`paused-replicas=0`) ; brouillon et soumission avec un `X-Correlation-Id` fixé ; 150 s d'arrêt (au-delà du délai de relance de 2 min) ; reprise ; requête Logs Insights sur les deux groupes jusqu'à l'apparition de `controle.resultat_applique`. Vert si le parcours couvre la Place de marché et le Contrôle, montre `controle.demande_relancee` (cause) et l'événement d'audit (article, révision, issue).
- **tir-poste** : `demo.sh --source poste` en arrière-plan (sortie affichée en direct). Au début de la vague de soumissions : deux acheteurs de test réservent le même article (201 puis 409, nouvel essai 200, fiche « réservé ») ; puis un Job pose un verrou d'écriture de 90 s sur la table `notification` d'Interactions (rôle de migration) : Interactions reste à 1 consommateur prêt mais n'acquitte plus, la file de décisions franchit le seuil KEDA (2), on relève le délai jusqu'au second consommateur prêt (≤ 60 s), puis le retour à 1 après vidage. À la fin : export Prometheus, archive du tir, `demo.sh --reservations` (nombre de commandes et chevauchements).
- **presignees** : en-tête CSP du front ; `/marche/v1/articles/{id}/photos` sur 10 fiches (URL émises, comptées, jamais affichées) ; 90 s d'attente ; comptage par `filter-log-events` (`X-Amz-Signature`, `X-Amz-Credential`, `X-Amz-Security-Token`) et par Logs Insights insensible à la casse, depuis le début de l'allumage (`--depuis` sinon). Vert si 0 occurrence sur une fenêtre non vide.
- **etalonnage** : `demo.sh --source cluster --perte aucune --sans-vague --sans-amorcage`, export Prometheus, tableau requêtes, débit, p95, médiane, erreurs comparé au tir `2026-12-09T1632Z-aws` (même source, quatre services, vague et perte d'un pod). La comparaison est reportée dans le relevé d'indicateurs du sprint 3.

## Ce qui demande Martin au navigateur

À faire pendant le tir (étape 7, environ 10 min sans intervention) ou pendant le contrôle après déploiement de l'étape 1 :

| US | Geste | Preuve à garder |
|---|---|---|
| US-022 AC6 | Se connecter avec le compte admin sur `https://collector.qvl-project.com` : un second facteur (OTP) est demandé ; se connecter avec un vendeur : aucun OTP | Deux captures (écran OTP de l'admin, accueil du vendeur sans OTP), dans `docs/mesures/US-022/` |
| US-008 AC3 | Ouvrir la console d'administration de Keycloak par port-forward (`kubectl --context collector -n identite port-forward svc/keycloak 18180:8080`, puis `http://127.0.0.1:18180/admin/`) et relever les comptes vendeur A, vendeur B, acheteur et admin du realm `collector` ; mots de passe générés pour la session, jamais versionnés | Capture de la liste des utilisateurs (sans mot de passe) |
| US-008 AC6 | Dans les outils de développement, onglet Réseau : relever la requête `token` de rafraîchissement, la rejouer une seconde fois avec le même `refresh_token` (« Copy as cURL ») : refus `invalid_grant` attendu | Capture du second appel refusé, jeton masqué |
| US-033 AC3 (repli) | Seulement si l'archive `reservation-pendant-tir` est rouge : se connecter comme acheteur et réserver un article publié pendant le tir, puis `bash tools/preuves-session-3.sh reservations --contexte collector` | Archive `double-reservation` |

Aucune capture ne doit montrer un jeton, un mot de passe ou l'adresse IP du poste.

## Après la session

1. Relire les archives (MT7) : aucun jeton, aucune adresse du poste, aucun identifiant de compte.
2. Commit des archives sur une branche `docs/mesures-session-aws-3`, puis report des résultats dans les US, le sprint 3 et le relevé d'indicateurs (comparaison d'US-033 AC1).
3. Restent hors de ce déroulé : US-004 AC9 (décision de Martin sur les exceptions Trivy), US-005 AC2 (G1 déclenché sans `down`) et AC3 (`up.sh --prolonger` après un nouveau « Start Lab »), US-030 AC7 (appel de « réserver » depuis Internet).

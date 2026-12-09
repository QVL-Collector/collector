# US-003 — Revue de code

| Champ | Valeur |
|---|---|
| US | [US-003 — Portes de sécurité bloquantes dans la CI](../../../backlog/US-003-portes-securite-ci.md) |
| Branche | Revue a posteriori sur `main` (HEAD `7ad8b29`). Livraison d'origine : PR #2 (`c87bdb9`, `0e5c523`, fusion `50b61dc`) |
| Date | 2026-12-09 |
| Périmètre | `.github/workflows/ci.yml` (jobs `secrets`, `sast`, `config`, étapes govulncheck et Trivy `image` des jobs `go` et `web`, job `securite`, planification quotidienne) ; `tools/ci/{secrets, govulncheck, semgrep, trivy, verifier-exceptions}.sh` ; `tools/ci/semgrep/` (règles et cas d'essai) ; `tools/ci/outils.yml` ; `.trivyignore` (relu, non modifié) ; `.semgrepignore` ; `.gitleaks.toml` |
| Références | [D10](../../decisions/D10-forge-ci-cd.md) (MP3, MP7, MP9), [D12](../../decisions/D12-indicateurs-qualite.md) (I6), [devsecops.md](../../processus/devsecops.md) § 3, [exigences-securite.md](../../securite/exigences-securite.md) (ES-05, ES-06, BP3) |
| Hors revue (connu) | Contrôle du realm (US-008), OpenAPI (US-009), `helm lint` des charts applicatifs et Trivy de la publication (US-007), ZAP baseline (fin de sprint). Pertinence de chaque exception de `.trivyignore` : relevée par les US qui les ont créées |
| Verdict | **Corrections nécessaires avant de déclarer BP3 démontrée** (0 bloquante, 5 majeures, 3 mineures, 2 suggestions) |

## Vérifications exécutées

Aucun appel AWS. Appels GitHub en lecture seule.

| Commande | Résultat |
|---|---|
| `bash tools/ci/verifier-exceptions.sh` | `actives: 30, echues: 0, bloquants: 0` |
| `AUJOURDHUI=2026-12-21 bash tools/ci/verifier-exceptions.sh` | Rouge : AWS-0053 et AWS-0040 « échue le 2026-12-20 », `bloquants: 2` (AC6, exception échue) |
| Identifiants de `.trivyignore` | 30 lignes d'exception, **24 identifiants distincts** ; 6 en double entre deux composants (voir majeure 3 et mineure 1) |
| `trivy config infra` (image épinglée de `tools/ci/outils.yml`) | `WARN [helm scanner] Skipping chart file_path="application" err="… images.transactions est obligatoire et épinglée par empreinte"`, code de sortie 0 ; aucune cible `application/templates/*` dans le rapport, alors que `canal/templates/*` et `observabilite/templates/*` y figurent (voir majeure 1) |
| `gitleaks git --log-opts HEAD` (même configuration que `secrets.sh` en `push`) | 119 commits, aucune fuite |
| `shellcheck --severity=style` sur les cinq scripts des portes | 0 constat |
| `actionlint`, `zizmor --offline --persona=pedantic` | 0 constat |
| `gh pr list --state all` (77 PR) | Aucune PR de démonstration BP3 (voir majeure 5) |

## Points forts

- **Portes fermées par défaut** : chaque script est en `set -euo pipefail` et dérive sa décision d'un rapport JSON ; un outil qui plante ou un rapport absent fait échouer `jq`, donc la porte (`secrets.sh:31`, `trivy.sh:36-51`, `govulncheck.sh:22-31`, `semgrep.sh:22-23`). Aucune porte ne peut passer au vert faute d'avoir tourné.
- **gitleaks bien cadré** : diff de la PR (`BASE..TETE`) en `pull_request`, historique complet de `HEAD` sinon, avec la raison écrite (une branche de démonstration ne rougit pas `main`, `secrets.sh:2-3`, `:19-26`) ; `--redact` ; `fetch-depth: 0`. Le job `secrets` ne dépend pas du filtre de chemins : il tourne sur toute PR.
- **Seuils conformes à devsecops.md § 3** : Trivy ne bloque une vulnérabilité que critique ou élevée **et** corrigeable (`trivy.sh:45`), une mauvaise configuration critique ou élevée (`:47`) et tout secret embarqué dans une image (`:48`) ; govulncheck ne bloque que l'atteignable (`govulncheck.sh:24`).
- **Semgrep sans échappatoire** : `--disable-nosem` (aucune exception en ligne sans entrée datée, MQ3), règles versionnées testées par `semgrep --test` sur leurs cas d'essai avant l'analyse (`semgrep.sh:16`), cas d'essai exclus de l'analyse (`.semgrepignore:9`).
- **Exceptions datées et contrôlées** : format vérifié ligne à ligne (champs obligatoires, échéance de 30 jours au plus depuis la création ou le renouvellement, exception échue rouge), date injectable pour les essais (`AUJOURDHUI`), erreurs annotées sur la ligne fautive du fichier (`verifier-exceptions.sh:37`). Rejoué au 2026-12-21 : rouge comme attendu.
- **Journaux publics limités aux compteurs (MQ5)** : identifiants et détails partent en SARIF dans l'onglet sécurité ; le JSON détaillé est supprimé après calcul (`trivy.sh:55`, `govulncheck.sh:35`, `semgrep.sh:25`) ; SARIF non publiés pour les PR de forks (`ci.yml:27`).
- **Outils épinglés par empreinte** (gitleaks, Trivy, Semgrep, govulncheck par version et somme du proxy Go), bases Trivy servies par trois miroirs (`outils.yml:41-42`), exécution quotidienne (`ci.yml:11-12`) qui fait réapparaître une vulnérabilité nouvellement publiée sur `main`.

## Issues

### Bloquantes

Aucune.

### Majeures

1. `tools/ci/trivy.sh:25`, `.github/workflows/ci.yml:171-173` — **le chart applicatif n'est jamais analysé par Trivy `config` (AC3), sans que la porte rougisse.**
   Constat : Trivy rend les charts Helm avec leurs valeurs par défaut. Les gabarits d'`infra/application` refusent volontairement des valeurs par défaut incomplètes (`fail` sur `images.transactions`, `templates/transactions.yaml:24` ; `base.destinations`, `templates/politiques-reseau.yaml:2`). Trivy journalise alors « Skipping chart » en `WARN`, sort en 0, et la porte est verte. Rejoué sur `infra/` avec l'image épinglée : aucune ressource d'`application/templates/` dans le rapport. Le chart qui déploie les quatre services (Deployments, contextes de sécurité, politiques réseau) échappe donc à l'analyse de configuration exigée par AC3 (« le chart rendu »), et l'échec est silencieux.
   Correction : dans `trivy.sh config`, rendre chaque chart applicatif avec les valeurs réellement déployées (`helm template infra/application -f infra/application/valeurs-aws.yaml`, idem `valeurs-k3d.yaml` si utile) dans un dossier temporaire de `rapports/`, l'analyser avec Trivy `config`, et faire échouer la porte si la sortie de Trivy contient « Skipping chart » (ou si le nombre de charts analysés diffère de celui des `Chart.yaml`). Traiter ensuite les constats éventuels. Dev : devops.

2. `.github/workflows/ci.yml:307-350` et `:393` — **Trivy `image` du front : ni SARIF ni compteurs I6 (AC7).**
   Constat : le job `web` analyse l'image `collector/web:ci` (`:345-350`), mais n'a pas `security-events: write`, ne publie pas `rapports/trivy-web-image.sarif` et ne conserve pas `rapports/i6-trivy-web-image.json` ; le job `securite` n'attend d'ailleurs pas `web` (`needs: [secrets, sast, config, go]`). Comme le journal public ne montre que des compteurs (MQ5), le détail d'un échec sur l'image du front n'est consultable nulle part, et l'indicateur I6 ignore cette image. AC7 exige SARIF et compteurs « à chaque exécution ».
   Correction : ajouter au job `web` `security-events: write`, une étape `upload-sarif` (catégorie `trivy-image-web`, même condition `SARIF_PUBLIABLE` que les autres) et un `upload-artifact` `i6-web` en `if: always()` ; ajouter `web` aux `needs` du job `securite`. Dev : devops.

3. `.trivyignore` (format), `tools/ci/verifier-exceptions.sh` — **les exceptions s'appliquent à tout le dépôt, pas au composant déclaré.**
   Constat : `.trivyignore` ignore un identifiant partout ; le champ `composant` n'est qu'un commentaire. Conséquences vérifiables : AWS-0053 (ALB public), AWS-0040 (API EKS publique) et KSV-0056 (rôle qui gère les ressources réseau) sont ignorés pour tout nouveau fichier Terraform ou manifeste qui reproduirait ces constats ailleurs ; les vulnérabilités de bibliothèques Go (stdlib, `x/net`, `x/crypto`, `grpc`) exemptées pour kube-state-metrics et cluster-autoscaler seraient aussi ignorées dans les images des services du projet si une régression de version les y réintroduisait (govulncheck ne couvre que l'atteignable). Six identifiants figurent déjà deux fois, pour deux composants différents. Cela contredit devsecops.md § 3, qui rattache chaque exception à un composant.
   Correction : passer au format `.trivyignore.yaml` de Trivy, qui rattache une exception à des chemins (`paths`) ou à des paquets (`purls`), avec les mêmes champs de traçabilité ; adapter `verifier-exceptions.sh` à ce format. Faute de mieux à court terme, documenter la portée globale dans devsecops.md § 3 et le rappeler à chaque relecture d'exception. Le fichier n'a pas été modifié par cette revue. Dev : devops, validation Sécurité.

4. `tools/ci/verifier-exceptions.sh:55-57` — **le champ `validation` n'est contrôlé qu'en présence, pas en contenu.**
   Constat : l'en-tête du script attend `<Sécurité AAAA-MM-JJ, Martin AAAA-MM-JJ>` (`:8`) et devsecops.md § 3 exige « fonction Sécurité, puis Martin ». Le contrôle accepte toute valeur non vide. Résultat sur `main` : AWS-0053 et AWS-0040 portent « Sécurité à confirmer » depuis le 2026-11-20, et les autres entrées « revue Sécurité à l'audit J6 » ; toutes sont actives et la porte est verte. AC6 conditionne le passage de la porte à une exception validée.
   Correction : exiger dans le champ une date de validation Sécurité et une date de validation Martin (expression régulière sur `Sécurité [0-9]{4}-[0-9]{2}-[0-9]{2}` et `Martin[ ,]*[0-9]{4}-…`), et rejeter les mentions « à confirmer ». Attention : appliquée telle quelle, la règle rougira `main` tant que la fonction Sécurité n'aura pas validé les entrées actuelles, ce qui est le comportement attendu ; prévoir la validation avant la fusion du correctif. Dev : devops, validation Sécurité.

5. `backlog/US-003-portes-securite-ci.md`, section « Réalisation et preuves restantes » — **démonstration BP3 (AC8) et preuves GitHub non archivées ; contrôle des exceptions sans test automatisé.**
   Constat : la fiche liste les preuves restant à faire sur GitHub pour AC1 à AC8, dont la branche BP3 (dépendance vulnérable et secret fictif : PR rouge et non fusionnable, `main` verte). Aucun rapport de tests n'existe pour US-003, aucune PR de démonstration ne figure parmi les 77 PR du dépôt, et aucune trace n'est archivée dans `docs/`. Or `exigences-securite.md` déclare ES-05 et ES-06 « Démontrée (BP3) » et la Definition of Done est cochée. Par ailleurs, la preuve d'AC6 (exception valide puis échue) n'a été faite qu'une fois sur le poste : `verifier-exceptions.sh` n'a pas de test dans `tools/tests/`, alors que son analyse ligne à ligne est le seul garde de la porte d'exceptions.
   Correction : (a) rejouer la démonstration BP3 sur une branche jetable, archiver la PR rouge, le refus de fusion et l'exécution verte de `main` dans `docs/rapports/tests/US-003-rapport-tests.md`, avec les liens SARIF par porte (AC1 à AC7) ; (b) ajouter `tools/tests/verifier-exceptions.sh` (cas : exception complète, champ manquant, échéance à 31 jours, exception échue via `AUJOURDHUI`, plusieurs identifiants d'un même bloc, renouvellement). Renseigner ensuite le Suivi de la fiche. Dev : testeur (a), devops (b).

### Mineures

1. `tools/ci/verifier-exceptions.sh:71-76` — **compteur I6 des exceptions surévalué.** `actives` compte les lignes, pas les identifiants : 30 au lieu de 24 aujourd'hui, à cause des doublons. Par ailleurs, `.trivyignore` répète onze fois le même bloc pour les identifiants de cluster-autoscaler alors que le format permet plusieurs identifiants sous un même bloc (comme pour kube-state-metrics). Correction : compter les identifiants distincts (tableau associatif) et signaler les doublons ; regrouper les blocs identiques à la prochaine révision du fichier, avec la majeure 3. Dev : devops.

2. `tools/ci/semgrep.sh:19-23` — **une erreur d'analyse Semgrep ne bloque pas.** `erreurs_outil` est compté mais exclu de `bloquants` ; sans `--strict`, Semgrep sort en 0 quand un fichier n'a pas pu être analysé (erreur d'analyse syntaxique non fatale). Un fichier non analysé échappe donc aux règles sans rougir la porte. Correction : ajouter `--strict`, ou inclure `erreurs_outil` dans `bloquants`. Dev : devops.

3. `docs/securite/exigences-securite.md:462-463`, `:623-624` — **statut « Démontrée (BP3) » sans preuve archivée.** À ramener à « Implémentée » jusqu'à l'archivage de la majeure 5, puis à rétablir avec le lien du rapport. Dev : devops.

### Suggestions

- **s1** — `tools/ci/govulncheck.sh:19-20` : l'analyse complète tourne deux fois (JSON puis SARIF). Sur les modules les plus gros, c'est le poste le plus long après les tests. Conserver une seule analyse JSON et produire le SARIF à partir d'elle, ou paralléliser les deux appels. Dev : devops.
- **s2** — `.github/workflows/ci.yml:167` et `:279` : la clé de cache Trivy inclut `github.run_id`. Chaque exécution enregistre donc une nouvelle copie de la base par job (config et chaque module Go), ce qui consomme vite le quota de cache du dépôt et évince d'autres caches (Go, npm). Une clé journalière (`trivy-<date>`) suffit, puisque la base change au plus quelques fois par jour. Dev : devops.

## Points contrôlés sans remarque

- AC1 : gitleaks en PR sur le diff, sur `push` et planification sur l'historique complet ; SARIF catégorie `gitleaks`.
- AC2 : govulncheck exécuté même si les tests échouent (`ci.yml:257`), installé à une version épinglée.
- AC4 : règles `import "C"`, `regexp2`, contournements de vérification (`InsecureSkipVerify`…) et `dangerouslySetInnerHTML`, toutes en `ERROR`, cas d'essai Go et TSX.
- AC5 : Trivy `image` sur chaque image de service construite en PR et en planification (`ci.yml:262-285`), SARIF et compteurs publiés.
- AC6 : échéances de `.trivyignore` toutes à 30 jours au plus de leur création ; la plus proche (AWS-0053, AWS-0040) le 2026-12-20.
- Exemple non actif en tête de `.trivyignore` : ignoré par le contrôle (préfixe `#   #`), sans effet sur Trivy.

## Synthèse

| Gravité | Nombre | Dev |
|---|---|---|
| Bloquante | 0 | — |
| Majeure | 5 | devops (1, 2, 3, 4, 5b), testeur (5a), validation Sécurité (3, 4) |
| Mineure | 3 | devops |
| Suggestion | 2 | devops |

Prêt à fusionner : **avec corrections**. Les portes sont bien construites et fermées par défaut ; les écarts majeurs sont un angle mort réel (chart applicatif non analysé), une porte d'exceptions plus permissive que la règle (portée globale, validation non vérifiée), un rapport manquant pour l'image du front et l'absence de preuve archivée de BP3.

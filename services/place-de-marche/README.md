# Service Place de marché

Module Annonces : catalogue public, brouillons du vendeur, photos, catégories, soumission au contrôle de publication, application de son résultat et diffusion des décisions de publication. Module Réservations : « réserver » pour Transactions. Module Comptes minimal : statut des vendeurs (inscription, suspension). Go, bibliothèque standard, `pgx`, `goose`, `libs/platform` ([D04](../../docs/decisions/D04-stack.md)). Contrats : [`contracts/api/place-de-marche/v1.openapi.yaml`](../../contracts/api/place-de-marche/v1.openapi.yaml), [`interne-v1.openapi.yaml`](../../contracts/api/place-de-marche/interne-v1.openapi.yaml) (port interne), messages [`controle.demande`, `controle.resultat` et `publication.decidee` v1](../../contracts/README.md).

## Sous-commandes et ports

| Commande | Rôle | Compte de base attendu |
|---|---|---|
| `place-de-marche serve` (par défaut) | API publique sur `ADRESSE_API`, API interne sur `ADRESSE_INTERNE`, santé sur `ADRESSE_GESTION`, métriques sur `ADRESSE_METRIQUES`, relais de l'outbox et consommateur des résultats de contrôle | `marche_execution` |
| `place-de-marche migrate` | Applique les migrations embarquées, puis s'arrête (Job Helm `pre-install`, `pre-upgrade`) | `marche_migration` |
| `place-de-marche suspendre <compte-id>`, `place-de-marche retablir <compte-id>` | Suspend ou rétablit un compte vendeur, puis s'arrête (voir « Comptes ») | `marche_migration` |
| `place-de-marche rejouer --depuis <RFC3339> [--jusqu-a <RFC3339>]` | Rejoue l'outbox sur une fenêtre, puis s'arrête (voir « Contrôle fermé par défaut ») | `marche_migration` |

| Port | Contenu | Exposition |
|---|---|---|
| 8080 | `/marche/v1/...` | Routé par l'ALB |
| 8081 | `/interne/v1/...` (« réserver », second serveur HTTP) | Jamais routé ; Service `ClusterIP`, joignable par Transactions seul (politique réseau) |
| 9090 | `GET /sante` (vivant), `GET /disponibilite` (base joignable ; ni Keycloak ni le broker interrogés) | Jamais routé ; sondes Kubernetes |
| 9091 | `GET /metrics` : requêtes HTTP des ports 8080 et 8081, canal, attente de l'outbox ([catalogue](../../libs/platform/metrics/README.md), US-015) | Jamais routé ; ouvert au seul Prometheus |

## Catalogue public (US-010, US-023)

Sans jeton : `GET /marche/v1/articles?categorie&page&taille` (du plus récemment publié au plus ancien) et `GET /marche/v1/articles/{id}`. Seuls les articles `publie` sont lus ; un article inexistant ou non publié répond le même 404. Aucune donnée du vendeur n'est exposée. Paramètre répété, vide ou hors bornes : 400 ; catégorie inconnue : 400 `categorie_inconnue`. Liste lue en transaction `READ ONLY` `REPEATABLE READ` (total et page cohérents), fiche en lecture directe ; index partiels `etat = 'publie'` (migration 00004).

Chaque entrée et la fiche portent `reserve` (US-030 AC3) : `true` si `reserve_jusqu_a > now()`, lu à l'horloge de la base. Un article réservé reste au catalogue, à sa place, et n'est plus réservable ; la réservation ne touche pas `modifie_le`.

## Réserver (US-030)

`POST /interne/v1/articles/{id}/reservations`, servi par un second serveur HTTP sur `ADRESSE_INTERNE` (8081), jamais par le serveur public : le chemin n'existe pas sur 8080. Aucun corps n'est lu. Contrôles dans l'ordre de [D06](../../docs/decisions/D06-authentification-autorisation.md) (MA6), chaque échec sans détail :

1. `Authorization: Bearer <jeton de service>` : vérification complète (RS256, `iss`, `exp`, `typ` = `Bearer`, `aud` contient `place-de-marche`), `azp` = `RESERVATION_CLIENT_AUTORISE` (`transactions`), `scope` contient `reserver`. Absent ou refusé (dont un jeton d'utilisateur) : 401.
2. `X-Collector-User-Token: <jeton de l'acheteur>` (jeton brut, une seule occurrence) : vérification complète et indépendante, `azp` = `OIDC_CLIENT_AUTORISE` (`collector-web`), rôle `acheteur`. Absent, répété, refusé (dont un jeton de service) ou sans le rôle : 403. L'acheteur est le `sub` de ce jeton.

Dans une transaction (D07 Q3, option R1) : `pg_advisory_xact_lock(hashtextextended(<acheteur>, 0))` ; réservation active de l'acheteur sur un autre article → 409 `reservation-deja-active` ; puis `UPDATE` conditionnel de l'article (`etat = 'publie'`, non vendu, prix renseigné, vendeur différent de l'acheteur, libre, expiré ou déjà tenu par cet acheteur) qui garde `reservation_id` et `reserve_jusqu_a` si l'acheteur tient déjà l'article, sinon en tire de nouveaux (`now() + durée`). Aucune ligne : article inexistant, non publié, vendu ou mis en vente par l'acheteur lui-même → 422 `article-non-reservable`, réponse identique dans tous ces cas (un vendeur ne réserve jamais son propre article, décision de Martin, 2026-11-16, US-030) ; sinon réservé par un autre → 409 `article-deja-reserve`. Identifiant mal formé dans le chemin : 404. Chaque réservation est journalisée dans la table `reservation` (`INSERT … ON CONFLICT (id) DO NOTHING`) : 201 pour une réservation nouvelle, 200 pour le nouvel essai, même réservation et même échéance. Journal Info `reservations.article_reserve` (`reservation_id`, `article_id`, `acheteur_id`, `nouvelle`).

Réponse : `reservationId`, `articleId`, `titre` (lu dans l'article, figé par Transactions, US-032), `echeance` (UTC), `prix` et `fraisDePort` (`montantCentimes`, `devise`) lus dans l'article, frais de port à 0 s'ils ne sont pas renseignés. Échéance : `min(RESERVATION_DUREE, RESERVATION_DUREE_MAX)`, horloge de la base ; aucune expiration planifiée, « réservé » se lit sur l'échéance. Après l'échéance, l'article redevient disponible (`reserve` faux au catalogue) et un nouvel essai, du même acheteur ou d'un autre, tire un nouveau `reservationId` et une nouvelle échéance (201). Le jeton de l'acheteur n'est jamais journalisé (en-tête absent des journaux d'accès, clé `x-collector-user-token` masquée).

Déploiement (US-032) : cette version doit être déployée **avant** Transactions, qui exige `titre` et répond 503 à toute réservation sans lui ; un Transactions antérieur ignore ce champ.

## Garanties de la réservation (US-031)

- **Concurrence** : deux acheteurs sur le même article sont ordonnés par le verrou de ligne de l'`UPDATE` conditionnel, qui relit sa condition après l'attente : un seul obtient la ligne, l'autre reçoit 409 `article-deja-reserve`. Deux demandes d'un même acheteur (double clic, deux articles) sont sérialisées par le verrou consultatif : la seconde voit la première validée, renvoie la même réservation (200) ou 409 `reservation-deja-active`.
- **Article réservé figé** : tant que `reserve_jusqu_a > now()`, ou si l'article est `vendu`, `PUT /marche/v1/vendeur/articles/{id}` et `POST …/{id}/soumission` répondent 409 `urn:collector:probleme:article-reserve`, sans détail (ni acheteur ni échéance), avant tout autre conflit ; contenu, prix, frais de port et révision inchangés. Le contrôle est atomique avec l'écriture : la modification lit l'état sous `SELECT … FOR UPDATE`, et les trois `UPDATE` vendeur (brouillon, recontrôle, soumission) portent la condition `NOT (vendu OR reserve_jusqu_a > now())`, comme le prévoit D07 Q3. Aucune route « retirer » dans le POC : le retrait passe par une modification qui renvoie l'article au contrôle (US-021), donc le refus de la modification couvre le retrait (décision du 2026-11-16, US-031).
- **Décision d'admin et résultat du contrôle** : ils ne s'appliquent qu'à un article `a_verifier` ou `en_controle` ; un article réservé est `publie` et n'en sort que par une modification, refusée. Ils ne peuvent donc pas dépublier un article réservé.

## Cycle de soumission (US-013)

1. `POST /marche/v1/vendeur/articles/{id}/soumission` avec `{"revision": n}` : article brouillon ou refusé du vendeur, révision lue exigée (409 si périmée, 404 si l'article est à un autre vendeur). Dans une transaction : état `en_controle`, révision + 1, motif effacé, demande `controle.demande` v1 écrite dans la table `outbox`. Réponse 202.
2. Relais de l'outbox (une goroutine par réplica, `FOR UPDATE SKIP LOCKED`, lots de 50 toutes les 500 ms) : publie sur l'échange `controle.demandes`, clé `v1`, propriété `user-id` = `CANAL_UTILISATEUR`, attend la confirmation du broker, puis renseigne `publie_le`. Dans un lot, les messages routés sont marqués publiés ; un message sans file de destination ou un lot refusé par le broker reste en attente, avec un journal `outbox.essai_differe` et une attente croissante entre essais (jusqu'à 10 s). Rejeu, purge et filet de relance : voir « Contrôle fermé par défaut ».
   La demande porte `seller.account_id` (sujet du jeton), `seller.member_since` (date UTC d'inscription) et `seller.suspended`, lus dans la même transaction par l'interface interne du module Comptes (voir « Comptes »), sans email ni nom. Même lecture pour la revalidation (US-021).
3. Consommateur de la file `pdm.resultats-controle` (acquittement manuel, préchargement 10) : un message dont le `user-id` n'est pas `CANAL_EMETTEUR_ATTENDU`, ou non conforme au contrat, est rejeté sans remise en file (vers `pdm.resultats-controle.ecartes`) et journalisé (`canal.message_ecarte`, voir « Contrôle fermé par défaut »). Un résultat n'est appliqué que si l'article est `en_controle` à la révision du résultat ; sinon (doublon, révision périmée) il est acquitté sans effet. L'application écrit l'état, le motif, et une ligne dans `resultat_controle` (journal des résultats, une issue par révision).
4. Une erreur transitoire (base indisponible) ne rejette jamais le message : le consommateur réessaie avec une attente croissante, sans acquitter.

## Contrôle fermé par défaut (US-024)

- **Jamais publié sans contrôle** : seuls deux chemins mènent à `publie`, l'application d'un résultat `publie` du Contrôle sur un article `en_controle` à la même révision, et la décision d'un admin sur un article `a_verifier` (lui-même issu d'un résultat). La soumission n'attend pas le broker : l'article reste `en_controle`, hors du catalogue, tant qu'aucun résultat n'est appliqué, Contrôle arrêté ou non.
- **Reprise sans perte ni doublon** : la demande attend dans l'outbox ou dans la file durable `controle.demandes` ; au retour du Contrôle, le résultat est appliqué une fois. Un doublon, ou un résultat pour une révision dépassée, touche zéro ligne : acquitté sans effet, journal `controle.resultat_ignore`.
- **Mise à l'écart** : un message refusé par le consommateur (émetteur inattendu, JSON illisible, champ manquant, type ou version inconnus) part vers `<file>.ecartes` sans nouvel essai, sans bloquer les suivants ; un message relivré sans fin (plantage pendant son traitement) y part après 5 livraisons (`delivery-limit` 4, [infra/canal](../../infra/canal/README.md)). Chaque mise à l'écart par le consommateur produit un journal Warn `event=canal.message_ecarte` (`file`, `file_ecartes`, `message_id`, `emetteur`, `motif`, `relivre`) et incrémente `canal_messages_ecartes_total` (`file`, `motif`), base de l'alerte d'US-015 ; les mises à l'écart faites par le broker se lisent sur la longueur des files `.ecartes`.
- **Filet de relance** ([D05](../../docs/decisions/D05-communication-interservice.md), [D02](../../docs/decisions/D02-decoupage-applicatif.md)) : `article.demande_controle_le` date le dernier envoi au contrôle et `article.relances` compte les relances de la révision en cours (migrations 00007 et 00008). La soumission et le recontrôle posent la date et remettent `relances` à 0. Au démarrage puis toutes les 30 s, chaque réplica relance les articles `en_controle` pour lesquels `demande_controle_le + min(2 min × 2^relances, 1 h) <= now()` (lots de 50, `FOR UPDATE SKIP LOCKED`) : dans une transaction, date d'envoi remise à maintenant, `relances` + 1, et nouvelle `controle.demande` v1 dans l'outbox, reconstruite à partir de l'article, pour la **même révision**. Relances après 2, 4, 8, 16, 32 min, puis toutes les heures, sans arrêt définitif (décision de Martin, 2026-11-06, US-024). Journal Warn `event=controle.demande_relancee` (`article_id`, `revision`, `relances`, `prochaine_dans`, avec la corrélation de la soumission) ; échec : `controle.relance_en_echec`, nouvel essai au balayage suivant. Rythme injecté par `controle.SafeguardTiming` (délai initial, plafond, période), valeurs de production dans `serve.go`. Les doublons de résultat sont absorbés par la garde de révision et `resultat_controle_une_issue_par_revision`.
- **Rejeu de l'outbox (MC9)** : `place-de-marche rejouer --depuis <RFC3339> [--jusqu-a <RFC3339>]`, lancé en Job par l'exploitation, même configuration que `suspendre`. Remet `publie_le` à `NULL` pour les seules lignes publiées dans `[depuis, jusqu-a[` (`jusqu-a` vaut maintenant par défaut) ; aucune autre colonne ni ligne n'est touchée, le relais les republie avec leur identifiant d'origine. Fenêtre refusée si le début ne précède pas la fin, si la fin est dans le futur, ou si le début remonte au-delà de la conservation lue en base (`conservation_outbox()`, 7 jours), vérifiée dans la même transaction que le rejeu. Trace : journal Info `event=outbox.rejeu` (`correlation_id`, `depuis`, `jusqu_a`, `lignes`), plus la création du Job dans le journal du plan de contrôle. Sans risque de double effet : les consommateurs sont idempotents (garde de révision).
- **Purge de l'outbox (MC8)** : chaque réplica appelle, au démarrage puis toutes les heures, la fonction `purger_outbox_publiee()` (migrations 00007 et 00008), qui supprime les lignes publiées depuis plus que `conservation_outbox()` (fonction `IMMUTABLE`, 7 jours, seule source de cette durée, lue aussi par le rejeu). `marche_execution` n'a pas `DELETE` sur `outbox` : seulement `EXECUTE` sur cette fonction `SECURITY DEFINER`, qui ne peut jamais supprimer une ligne non publiée. Journaux `outbox.purge` (`lignes`) et `outbox.purge_en_echec`.
- **Comptage I3** ([D12](../../docs/decisions/D12-indicateurs-qualite.md)), sur la base `marche`, après le tir :

```sql
WITH demande AS (
    SELECT (convert_from(o.corps, 'UTF8')::jsonb #>> '{data,article_id}')::uuid AS article_id,
           (convert_from(o.corps, 'UTF8')::jsonb #>> '{data,revision}')::integer AS revision,
           count(*) AS envois,
           bool_and(o.publie_le IS NULL) AS jamais_publiee
    FROM outbox AS o
    WHERE o.type_message = 'controle.demande'
    GROUP BY 1, 2
)
SELECT count(*)                                                                 AS demandes_emises,
       coalesce(sum(d.envois), 0) - count(*)                                    AS envois_relances,
       count(*) FILTER (WHERE d.jamais_publiee)                                 AS demandes_non_publiees,
       count(r.message_id)                                                      AS resultats_appliques,
       count(*) FILTER (WHERE r.message_id IS NULL AND a.revision > d.revision) AS demandes_depassees,
       count(*) FILTER (WHERE r.message_id IS NULL AND a.revision = d.revision) AS demandes_sans_resultat
FROM demande AS d
JOIN article AS a ON a.id = d.article_id
LEFT JOIN resultat_controle AS r ON r.article_id = d.article_id AND r.revision = d.revision;
```

  Une demande est comptée une fois par article et révision, quels que soient ses envois (relances du filet dans `envois_relances`). I3 tenu si `demandes_sans_resultat = 0` et `demandes_emises = resultats_appliques + demandes_depassees` (une demande dépassée est celle d'une révision remplacée par une modification avant son résultat, US-021). Sans modification pendant le tir, `demandes_emises = resultats_appliques`. Lisible par `marche_execution` comme par `marche_migration`. Le comptage ne vaut que dans la fenêtre conservée par la purge (7 jours) : une demande purgée n'est plus comptée, son résultat non plus.

## Recontrôle après modification (US-021)

`PUT /marche/v1/vendeur/articles/{id}` sur un article `publie`, `en_controle` ou `a_verifier` : dans une transaction qui verrouille la ligne (`SELECT … FOR UPDATE`), contenu remplacé, révision + 1, état `en_controle`, motif effacé et nouvelle demande `controle.demande` v1 dans l'outbox. L'article quitte le catalogue sans seuil. Tout résultat portant sur l'ancienne révision est acquitté sans effet (étape 3). Brouillon et refusé : modification sans contrôle, comme avant.

Le service ne déclare aucune file ni aucun échange : la topologie est posée par l'IaC ([D05](../../docs/decisions/D05-communication-interservice.md)). Une file ou un échange absent, ou un droit refusé, arrête le service en erreur.

## Articles à vérifier (US-022)

Routes réservées au rôle `admin` (403 pour tout autre rôle, 401 sans jeton valide) :

- `GET /marche/v1/admin/articles?page&taille` : articles `a_verifier`, du plus ancien au plus récent (index partiel `article_a_verifier_idx`), avec le contenu de la révision examinée, le motif du contrôle et `vendeurId`.
- `POST /marche/v1/admin/articles/{id}/decision` avec `{"revision": n, "decision": "publier" | "refuser", "motif"?}` : `publier` donne `publie`, `refuser` donne `refuse` avec un motif de la liste fermée (`annonce_incomplete`, `coordonnees_detectees`, `prix_abusif`, `article_interdit`, `vendeur_non_fiable`). La révision ne change pas. 409 `revision-perimee` si l'article est passé à une autre révision, 409 `article-non-a-verifier` s'il n'est plus à vérifier, 422 `saisie-invalide` sur le motif (absent pour refuser, présent pour publier, hors liste).

Dans la même transaction que la décision, une ligne est ajoutée à `decision_admin` (admin, article, révision, décision, motif, date ; une seule décision par révision). Le rôle d'exécution peut seulement y insérer et lire : ni `UPDATE` ni `DELETE`. Après le commit, un événement d'audit `event=annonces.decision_admin`, `audit=true` reprend les mêmes champs (voir « Journaux et audit »).

## Diffusion des décisions de publication (US-028)

Chaque décision appliquée écrit `publication.decidee` v1 dans l'outbox, dans sa propre transaction : application d'un résultat du Contrôle (`publie`, `refuse`, `a_verifier`, étape 3 du cycle de soumission) et décision d'un administrateur (`publie`, `refuse`). Un résultat sans effet (doublon, révision périmée) n'émet rien. L'événement porte `article_id`, `revision`, `seller_id`, `issue`, `reason` (sauf `publie`) et `decided_at` (`modifie_le` de l'article), sans aucun contenu saisi. Le relais le publie sur l'échange `pdm.evenements` (topic), clé `publication.decidee.v1` ; seule l'identité de la Place de marché a le droit d'y écrire, et seulement cette clé ([infra/canal](../../infra/canal/README.md)). Encodage : paquet `internal/annonces/diffusion`. Abonné : [Interactions](../interactions/README.md).

## Photos (US-020)

Choix F1 de [D07](../../docs/decisions/D07-donnees.md) : dépôt par l'API, ré-encodage, bucket S3 privé, lecture par URL présignée. Une photo par article par défaut (ordre de coupe du sprint 2).

| Route | Accès | Effet |
|---|---|---|
| `POST /marche/v1/vendeur/articles/{id}/photos` | vendeur propriétaire, débit limité | Dépose une photo, 201 avec la photo et son URL |
| `DELETE /marche/v1/vendeur/articles/{id}/photos/{photoId}` | vendeur propriétaire | Retire la photo, 204 |
| `GET /marche/v1/vendeur/articles/{id}/photos` | vendeur propriétaire, tout état | Liste avec URL présignées |
| `GET /marche/v1/articles/{id}/photos` | public, article publié seulement | Liste avec URL présignées |
| `GET /marche/v1/admin/articles/{id}/photos` | admin, tout état | Liste avec URL présignées, pour l'examen « à vérifier » |

- **Dépôt** : le corps est le fichier brut, sans multipart (le front l'envoie par `XMLHttpRequest`, `xhr.send(fichier)`, pour suivre la progression et pouvoir annuler) ; `Content-Type` et nom de fichier ignorés. Ordre : corps lu sous `http.MaxBytesReader` (413 au-delà de `PHOTOS_TAILLE_MAX_OCTETS`) ; propriété, état et nombre de photos de l'article vérifiés avant tout examen du fichier (un autre vendeur obtient 404 sans faire décoder quoi que ce soit) ; type reconnu par la signature du contenu, JPEG ou PNG seulement (415 pour GIF, WebP, SVG, faux `.jpg`, fichier vide ou tronqué) ; dimensions lues dans l'en-tête par `DecodeConfig`, refus 422 au-delà de `PHOTOS_PIXELS_MAX` ou de 65 535 pixels de côté, avant tout décodage (bombe de décompression) ; décodage par le décodeur du format reconnu, jamais par `image.Decode` ; décodages simultanés bornés par `PHOTOS_DECODAGES_SIMULTANES` (503 si aucun créneau ne se libère en 5 s) ; orientation EXIF d'un JPEG (étiquette 0x0112 du segment APP1, lue par un lecteur interne borné aux segments qui précèdent les données ; 8 cas, rotations et miroirs) appliquée par une vue sans copie des pixels ; ré-encodage JPEG qualité 85, transparence aplatie sur fond blanc : aucune métadonnée (EXIF, GPS, profil) ne survit, l'original n'est jamais stocké.
- **Objet** : clé `photos/<26 caractères base32 aléatoires, 130 bits>.jpg`, générée par le serveur ; `Content-Type: image/jpeg` fixé par le serveur ; chiffrement par le réglage par défaut du bucket (SSE-S3). Écrit dans S3 avant la ligne `photo` ; si la transaction échoue (article soumis entre-temps, plafond atteint), l'objet est supprimé et l'erreur métier est rendue ; si cette suppression échoue aussi, journal Warn `event=annonces.photo_orpheline` (`article_id`).
- **États** : dépôt et retrait seulement sur un article `brouillon` ou `refuse` ; sinon 409 `article-non-modifiable`, ou `article-reserve` s'il est réservé ou vendu. Au-delà de `PHOTOS_PAR_ARTICLE_MAX` : 409 `photos-limite-atteinte`. La révision de l'article ne change pas : une photo ne peut changer qu'avant la soumission, qui fige le compte de photos de la révision soumise. Le contrôle est atomique avec l'écriture (`SELECT … FOR UPDATE OF article`).
- **Retrait** : la ligne est marquée `retiree_le` (le rôle d'exécution n'a ni `DELETE` ni `UPDATE` sur les autres colonnes de `photo`), puis l'objet est supprimé ; un échec de suppression laisse un objet orphelin, journal Warn `event=annonces.photo_orpheline` (`photo_id`), vidé au plus tard par `down`.
- **Complétude** : chaque `controle.demande` porte `photo_count`, compté dans la transaction de la soumission, du recontrôle ou de la relance ; le Contrôle refuse un article sans photo (`annonce_incomplete`, règles v4). Contrat v1 inchangé, le champ y figurait déjà.
- **Lecture** : URL présignée `GET` de `PHOTOS_URL_DUREE` (10 min par défaut, 15 min au plus), avec `expireLe` dans la réponse. Article non publié demandé sur la route publique, ou article d'un autre vendeur sur la route du vendeur : 404, réponse identique à un article inexistant. Les URL ne sont jamais journalisées par le service ; le masque de `libs/platform/logging` retire en plus toute signature `X-Amz-*` d'un journal.
- **Accès S3** : client `aws-sdk-go-v2`, identifiants par la chaîne par défaut, soit en cluster le rôle du nœud lu par IMDSv2 ([D03](../../docs/decisions/D03-hebergement-orchestration.md), X6) ; aucune clé statique. Sommes de contrôle `WhenRequired` (compatibilité avec un S3 local).

### S3 en local

[`local/photos.compose.yml`](local/photos.compose.yml) lance SeaweedFS (S3 compatible, recommandé par D07 à la place de MinIO, non maintenu) et crée le bucket :

```powershell
docker compose -f services/place-de-marche/local/photos.compose.yml up -d
$env:PHOTOS_BUCKET = "collector-photos-local"
$env:PHOTOS_S3_ADRESSE = "http://127.0.0.1:8333"
$env:PHOTOS_S3_STYLE_CHEMIN = "true"
$env:AWS_ACCESS_KEY_ID = "local"
$env:AWS_SECRET_ACCESS_KEY = "local"
$env:AWS_EC2_METADATA_DISABLED = "true"
```

SeaweedFS lancé sans fichier d'identités n'exige aucune authentification : les URL présignées s'y ouvrent, mais leur signature et leur expiration ne s'y vérifient pas (à prouver sur le vrai bucket). Les identifiants `local` ne servent qu'à faire signer le SDK.

## Comptes (US-019)

Module `internal/comptes`, séparé d'Annonces. Table `compte` (migration 00006) : `id` (sujet du jeton), `inscrit_le`, `suspendu`, `suspendu_le` (renseigné si et seulement si suspendu). Aucune jointure ni clé étrangère avec `article`.

- **Inscription** : la création d'un brouillon et toute demande de contrôle (soumission, revalidation) inscrivent le vendeur dans leur transaction (`INSERT … ON CONFLICT DO NOTHING`, `inscrit_le = now()`). La migration inscrit les vendeurs existants avec la date de leur premier article.
- **Interface interne** lue par Annonces (`stockage.SellerAccounts`) : inscription et statut (date d'inscription, suspension), dans la transaction de l'appelant ; rien d'autre.
- **Pas d'API** : conformément à [D02](../../docs/decisions/D02-decoupage-applicatif.md) (module Comptes minimal, fictif, en lecture seule), aucune route HTTP ne lit ni ne modifie un compte.
- **Suspension, par l'exploitation** : `place-de-marche suspendre <compte-id>` et `place-de-marche retablir <compte-id>`, avec la même configuration de base que `migrate` (`BASE_DE_DONNEES_URL`, rôle `marche_migration`). Idempotent (la date d'une suspension déjà posée est conservée) ; identifiant invalide ou compte inconnu : arrêt en erreur. Événement d'audit `event=comptes.suspension` (voir « Journaux et audit »). Un vendeur suspendu garde l'accès à ses brouillons ; le Contrôle refuse ses soumissions (`compte_non_autorise`).

## Limitation de débit (US-027)

Intergiciel `libs/platform/ratelimit` (seau de jetons en mémoire), posé après l'authentification et le rôle, sur les deux routes qui déclenchent un contrôle, `POST /marche/v1/vendeur/articles/{id}/soumission` et `PUT /marche/v1/vendeur/articles/{id}` (recontrôle, US-021), et sur le dépôt de photo `POST /marche/v1/vendeur/articles/{id}/photos` (US-020). Le catalogue et les autres routes vendeur ne sont pas limités.

- Deux seaux par requête, débités ensemble : l'adresse du client et le compte (sujet du jeton). Le premier vide refuse : 429 Problem Details, `Retry-After` en secondes arrondies au supérieur, journal Info `event=http.debit_depasse` avec `adresse_client` (adresse lue), `cle` (clé du seau d'adresse, /64 en IPv6) et `limite` (`adresse` ou `compte`).
- Adresse du client : dernière valeur du dernier `X-Forwarded-For`, celle ajoutée par l'ALB en mode `append` ; à défaut, adresse source de la connexion. Une adresse IPv6 compte pour son /64. La confiance dans l'en-tête repose sur les NodePorts joignables depuis l'ALB seul (MS2, MS4).
- Adresse de tir : `LIMITE_DEBIT_TIR_ADRESSE`, posée par `tools/demo.sh` le temps d'un tir (`placeDeMarche.limiteDebit.tirAdresse`, D13 voie b), retirée à la fin du tir ou à son interruption, puis 429 rejoué (US-027 AC5) ; jamais versionnée ; ses requêtes (adresse et compte) suivent la limite de tir, toutes les autres la limite nominale. Aucune route ni en-tête de contournement (ME4, MT6).
- Mémoire bornée : seaux pleins purgés chaque minute, 50 000 clés au plus (éviction d'une clé quelconque au-delà).
- Écart V1 : limite par réplica, non partagée ; la limite effective est multipliée par le nombre de réplicas (architecture § 9.8).

## Journaux et audit (US-014)

Format commun : [`libs/platform/logging`](../../libs/platform/logging/README.md). Chaque requête HTTP reçoit un `correlation_id` (en-tête `X-Correlation-Id` repris s'il est un UUID, sinon tiré) et un `trace_id` (en-tête `traceparent` W3C repris s'il est bien formé, sinon tiré). Les deux sont recopiés dans chaque message écrit dans l'outbox : `correlation_id` dans l'enveloppe, `traceparent` dans la colonne `outbox.traceparent` (migration 00010) puis dans l'en-tête AMQP du même nom. Ils se retrouvent dans les journaux du Contrôle et dans ceux de l'application du résultat. `rejouer` et `suspendre`/`retablir` tirent les leurs. La soumission et le recontrôle gardent leur corrélation et leur `traceparent` sur l'article (`demande_controle_correlation_id`, `demande_controle_traceparent`, migration 00011) ; le filet de relance les reprend pour la demande réémise et pour son journal `controle.demande_relancee` (même `correlation_id`, même `trace_id`). Un article soumis avant cette migration reçoit les siens à sa première relance (décision de Martin, 2026-11-20, US-014).

Événements d'audit (`audit=true`, Info) :

| `event` | Quand | Champs |
|---|---|---|
| `controle.resultat_applique` | Résultat du Contrôle appliqué (pas pour un doublon ni une révision périmée) | `message_id`, `article_id`, `revision`, `issue`, `motif` (sauf `publie`), `version_regles` |
| `annonces.decision_admin` | Décision d'un administrateur appliquée | `admin_id` (sujet du jeton, jamais l'email), `article_id`, `revision`, `decision`, `motif` |
| `comptes.suspension` | `suspendre` ou `retablir` exécuté (décision de Martin, 2026-11-20) | `compte_id`, `auteur` (`exploitation` ; la personne se lit dans la création du Job, journal du plan de contrôle), `action` (`suspendre`, `retablir`), `suspendu` |

## Variables d'environnement

| Variable | Commande | Défaut | Contenu |
|---|---|---|---|
| `BASE_DE_DONNEES_URL` | toutes | obligatoire | `postgres://<rôle>:<mot de passe>@<hôte>:5432/marche?sslmode=verify-full&sslrootcert=<paquet RDS>` ; secret du rôle d'exécution pour `serve`, du rôle de migration pour `migrate`, `suspendre` et `retablir` |
| `BASE_DE_DONNEES_TLS_EXIGE` | toutes | `true` | `false` seulement en local : autorise un autre `sslmode` que `verify-full` |
| `OIDC_EMETTEUR` | `serve` | obligatoire | Émetteur exact, ex. `https://auth.<domaine>/realms/collector` |
| `OIDC_JEU_DE_CLES_URL` | `serve` | `<émetteur>/protocol/openid-connect/certs` | Adresse interne du jeu de clés si l'émetteur public n'est pas joignable depuis le cluster |
| `OIDC_AUDIENCE` | `serve` | `place-de-marche` | Audience exigée dans le jeton |
| `OIDC_CLIENT_AUTORISE` | `serve` | `collector-web` | Valeur exigée de `azp` |
| `CANAL_HOTE` | `serve` | obligatoire | Hôte AMQP du broker |
| `CANAL_PORT` | `serve` | `5672` | Port AMQP |
| `CANAL_VHOST` | `serve` | `collector` | Vhost |
| `CANAL_UTILISATEUR` | `serve` | obligatoire | Identité de la Place de marché sur le canal, aussi posée en `user-id` des messages publiés |
| `CANAL_MOT_DE_PASSE` | `serve` | obligatoire | Secret de cette identité, généré à chaque `up` (MC5) |
| `CANAL_EMETTEUR_ATTENDU` | `serve` | `controle` | Seul `user-id` accepté sur la file des résultats (MC2) |
| `LIMITE_DEBIT_PAR_MINUTE` | `serve` | `30` | Débit nominal par adresse et par compte, en requêtes par minute (entier ≥ 1) |
| `LIMITE_DEBIT_RAFALE` | `serve` | `10` | Rafale nominale (taille du seau, entier ≥ 1) |
| `LIMITE_DEBIT_TIR_ADRESSE` | `serve` | aucune | Adresse IP du poste de tir, posée par `tools/demo.sh` pendant un tir seulement ; vide : aucune limite relevée |
| `LIMITE_DEBIT_TIR_PAR_MINUTE` | `serve` | `6000` | Débit relevé pour l'adresse de tir, en requêtes par minute |
| `LIMITE_DEBIT_TIR_RAFALE` | `serve` | `200` | Rafale relevée pour l'adresse de tir |
| `ADRESSE_API` | `serve` | `:8080` | Écoute de l'API |
| `ADRESSE_INTERNE` | `serve` | `:8081` | Écoute de l'API interne (« réserver ») |
| `ADRESSE_GESTION` | `serve` | `:9090` | Écoute de la santé |
| `ADRESSE_METRIQUES` | `serve` | `:9091` | Écoute des métriques |
| `RESERVATION_DUREE` | `serve` | `10m` | Durée d'une réservation (`time.ParseDuration`, au moins `1s`) ; quelques secondes (ex. `5s`) pour la démonstration et les tests d'expiration |
| `RESERVATION_DUREE_MAX` | `serve` | `30m` | Plafond, au moins `1s` : l'échéance vaut `now() + min(RESERVATION_DUREE, RESERVATION_DUREE_MAX)` |
| `RESERVATION_CLIENT_AUTORISE` | `serve` | `transactions` | Valeur exigée de `azp` dans le jeton de service de « réserver » |
| `PHOTOS_BUCKET` | `serve` | obligatoire | Nom du bucket privé des photos (`BUCKET_PHOTOS` de `tools/lib.sh`) |
| `PHOTOS_REGION` | `serve` | `us-east-1` | Région du bucket |
| `PHOTOS_S3_ADRESSE` | `serve` | aucune | Point de terminaison S3 compatible (`http(s)://hôte:port`), en local seulement ; vide : AWS |
| `PHOTOS_S3_STYLE_CHEMIN` | `serve` | `false` | `true` pour l'adressage par chemin (S3 local) |
| `PHOTOS_URL_DUREE` | `serve` | `10m` | Validité des URL présignées, de `1s` à `15m` (MD7) |
| `PHOTOS_TAILLE_MAX_OCTETS` | `serve` | `5242880` (5 Mio) | Taille maximale d'un dépôt, de 1 Kio à 20 Mio |
| `PHOTOS_PIXELS_MAX` | `serve` | `16000000` | Plafond largeur × hauteur, jusqu'à 40 000 000 |
| `PHOTOS_PAR_ARTICLE_MAX` | `serve` | `1` | Photos par article, de 1 à 10 |
| `PHOTOS_DECODAGES_SIMULTANES` | `serve` | `2` | Décodages simultanés par réplica, de 1 à 8 ; la limite mémoire du conteneur se dimensionne sur `PIXELS_MAX × 8 octets × ce nombre` (≈ 256 Mo par défaut) |
| `AWS_*` | `serve` | aucune | Lus par la chaîne par défaut du SDK ; jamais en cluster (rôle du nœud), seulement pour un S3 local |
| `JOURNAL_NIVEAU` | toutes | `INFO` | `DEBUG`, `INFO`, `WARN`, `ERROR` ; journaux JSON sur la sortie standard |

## Rôles PostgreSQL attendus

Créés par l'amorçage de la base `marche`, avant toute migration ([D07](../../docs/decisions/D07-donnees.md), MD1, MD2) :

- `marche_migration` : propriétaire de la base et du schéma `public`, seul à exécuter du DDL ; secret livré au seul Job de migration.
- `marche_execution` : `NOSUPERUSER NOCREATEDB NOCREATEROLE`, propriétaire d'aucun objet, sans `CREATE` sur `public` ; nom fixe, car la première migration lui accorde `SELECT`, `INSERT`, `UPDATE` sur les tables et `USAGE`, `SELECT` sur les séquences par `ALTER DEFAULT PRIVILEGES`. Aucun `DELETE`, aucun droit sur la table de version de `goose`. Ni `UPDATE` sur `decision_admin`, `compte` et `reservation` (journaux) ; sur `photo`, `UPDATE` de la seule colonne `retiree_le` (migration 00010). Le relais garde sa transaction ouverte pendant la publication : `idle_in_transaction_session_timeout` est à poser sur ce rôle.

Une migration exécutée sans que `marche_execution` existe échoue.

## Limites d'entrée

Corps JSON de 32 Kio au plus (413 au-delà) ; photo de `PHOTOS_TAILLE_MAX_OCTETS` au plus (5 Mio par défaut) ; titre 200 caractères, description 5 000 ; prix jusqu'à 1 000 000 €, frais de port jusqu'à 1 000 €. Messages du canal : 64 Kio au plus, validés contre leur schéma avant décodage (MC6).

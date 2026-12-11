# US-020 — Ajouter une photo à un article, en toute sécurité

| Champ | Valeur |
|---|---|
| Epic | E3 Mise en vente contrôlée |
| Statut | Livrée : AC1 à AC7 et AC9 prouvés en test ([rapport](../docs/rapports/tests/US-020-rapport-tests.md)) ; AC8 prouvé sur AWS (bucket le 2026-12-09, CSP et journaux le 2026-12-11) |
| Sprint | 2 (J5), reportée au sprint 3 (session AWS 3, [sprint-3.md](sprints/sprint-3.md)) |
| Engagement | Ferme (ordre de coupe S2 n° 4 : une seule photo par article) |
| Estimation | 5 points |
| Dépend de | US-013 ; X6 validé par XP01 |
| Fonction(s) | Back, Front, DevOps (bucket, accès S3 par le nœud) |
| Service | Place de marché, Front |
| Critères grille | C3, C8 |
| Exigences | EF-04 (photos), EF-12, EF-17 (photo dans la complétude) |
| Branche | `feat/US-020-photo-securisee` |

## Récit

En tant que vendeur, je veux joindre des photos à mon article, afin que les acheteurs voient l'objet ; et en tant que plateforme, je veux qu'aucun fichier piégé ni aucune donnée de localisation ne soit publié.

## Critères d'acceptation

### Fonctionnels

- **AC1** — Given un brouillon, When le vendeur dépose une photo JPEG ou PNG sous la taille maximale, Then elle est ré-encodée, stockée dans le bucket privé sous un nom généré par le serveur et affichée dans son espace.
- **AC2** — Given un article sans photo, When il est contrôlé, Then il est « refusé » avec le motif « annonce incomplète » (critère photo ajouté à la complétude, règles v4 — version qui suit la v3 d’US-019, tranché par Martin le 2026-12-07 —, contrat v1 inchangé).
- **AC3** — Given une photo de test portant des coordonnées GPS fictives, When l'article est publié, Then la photo servie ne contient plus aucune métadonnée de localisation.
- **AC4** — Given un article publié, When un visiteur affiche sa fiche, Then ses photos sont servies par une URL présignée de courte durée.

### Non fonctionnels

- **AC5 (Sécurité)** — Given un fichier dont le contenu n'est pas une image mais dont l'extension est `.jpg`, ou un fichier GIF, WebP ou SVG, When il est déposé, Then il est refusé (415).
- **AC6 (Sécurité)** — Given un fichier au-delà de la taille maximale, When il est déposé, Then la réponse est 413 ; given une image aux dimensions excessives (bombe de décompression), Then elle est refusée sans saturer la mémoire du pod.
- **AC7 (Autorisation)** — Given la photo d'un article non publié du vendeur A, When le vendeur B ou un visiteur demande son URL, Then la réponse est 404.
- **AC8 (Sécurité)** — Given le bucket, When l'inventaire est fait, Then l'accès public est bloqué, le chiffrement actif, les requêtes non TLS refusées ; la politique de sécurité du contenu limite `img-src` au bucket ; aucune URL présignée n'apparaît dans les journaux.
- **AC9 (Accessibilité)** — Given le dépôt de photo, When il est utilisé au clavier, Then il est opérable et chaque photo affichée a un texte alternatif.

## Sécurité

| Exigence | Comment l'US la sert | AC |
|---|---|---|
| ES-17 | Upload sécurisé : contenu vérifié, taille, ré-encodage, géolocalisation retirée | AC1, AC3, AC5, AC6 |
| ES-04 | Photo non publiée invisible pour autrui | AC7 |
| ES-07 | Bucket privé, chiffré | AC8 |

Mesures : MD5 à MD9. Frontière : stockage des photos.

## Tests attendus

| Type | Outil | Ce qui est prouvé | Fonction |
|---|---|---|---|
| Unitaire back | `go test`, fuzzing du décodage | AC5, AC6 | Back |
| Intégration | testcontainers-go | AC1, AC3 | Back |
| Sécurité négative | Playwright API (fichiers piégés, autre vendeur) | AC5 à AC7 | Test |
| Après déploiement | Inventaire du bucket, recherche d'URL présignée dans CloudWatch | AC8 | DevOps |
| E2E et accessibilité | Playwright, axe-core | AC1, AC4, AC9 | Test |

## Hors périmètre

- Antivirus, traitement d'image au-delà du ré-encodage : hors POC.

## Décisions liées

- [D07 — Données](../docs/decisions/D07-donnees.md) (F1, conditionnée à X6) · [D04](../docs/decisions/D04-stack.md) (`CGO_ENABLED=0`)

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
| Rapport de test | [US-020-rapport-tests.md](../docs/rapports/tests/US-020-rapport-tests.md) |
| Rapport de revue de code | [US-020-revue-code.md](../docs/rapports/revues/US-020-revue-code.md) |
| Validation Martin | AAAA-MM-JJ |
| Livraison (PR / merge) | https://github.com/QVL-Collector/collector/pull/59 |

À la livraison ([PR #59](https://github.com/QVL-Collector/collector/pull/59)) : rejouer AC2 d'[US-023](US-023-catalogue-filtre-fiche.md) (photos sur la fiche), couvert par cette US (décision du 2026-12-07).

### Session AWS 2 du 2026-12-09

Preuve : [inventaire-bucket-2026-12-09.txt](../docs/mesures/US-020/inventaire-bucket-2026-12-09.txt).

| AC | Résultat sur AWS |
|---|---|
| AC8 — bucket | Chiffrement SSE-S3 (`AES256`, clé de bucket, SSE-C bloqué), 4 blocages d'accès public, politique `RefusHorsTLS` (`aws:SecureTransport` false refusé) |
| AC8 — CSP | **Non conforme au moment de la mesure** : `img-src 'self' blob: 'self'`, origine du bucket absente (`COLLECTOR_PHOTOS_ORIGIN` non posé). Corrigé par [PR #74](https://github.com/QVL-Collector/collector/pull/74) (hôte exact du bucket) ; à revérifier à la prochaine session |
| AC8 — journaux | **Non prouvé** : la recherche de `X-Amz-Signature` dans `/collector/app` a échoué (`InvalidParameterException`, nom de groupe mal transmis par la commande). Seul indice : valeurs piégées `X-Amz-Signature` et `X-Amz-Credential` absentes de CloudWatch (US-014 AC5). À rejouer |

Déploiement : `PHOTOS_BUCKET` n'était pas transmis par le chart (Place de marché en `CrashLoopBackOff`), corrigé par [PR #74](https://github.com/QVL-Collector/collector/pull/74) ; articles d'amorçage du tir désormais avec photo (règles v4, AC2).

### Session AWS 3 du 2026-12-11

Preuves : [journaux-presignees-2026-12-11.txt](../docs/mesures/US-020/journaux-presignees-2026-12-11.txt), Playwright sur le site déployé [playwright-20261211T135229Z](../docs/mesures/US-020/playwright-20261211T135229Z/liste.txt) ([rapport HTML](../docs/mesures/US-020/playwright-20261211T135229Z/rapport-html/index.html)).

| AC | Résultat sur AWS |
|---|---|
| AC8 — CSP | `img-src 'self' blob: https://collector-photos-<suffixe>.s3.us-east-1.amazonaws.com` : limité au bucket des photos (hôte exact) et à l'origine du site ; Playwright : photo d'un article publié servie par le bucket, aucune violation CSP |
| AC8 — journaux | 10 URL présignées réellement émises dans la fenêtre (recherche non vide par construction) ; après 90 s d'acheminement, 0 occurrence de `X-Amz-Signature`, `X-Amz-Credential`, `X-Amz-Security-Token` (y compris insensible à la casse) dans les événements de la fenêtre du 13:08:44Z au 14:15:10Z (`/collector/app` : 112 984 ; `/collector/audit` : 3 800) |

Tous les AC sont prouvés (DT-10 et SEC-J6-06 remboursés).

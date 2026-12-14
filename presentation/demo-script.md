# Démonstration de soutenance — scénario minuté et plan B

Diapo 13 du [plan de soutenance](plan-soutenance.md). Durée : **6 min**, puis la fin du tir pendant la diapo 14 (45 s).
Critères visés : C3 (fonctionnalité métier), C5 (environnement managé, disponibilité, montée en charge), C10 (démonstration préparée).
La consigne exige un **test de charge en soutenance** (M16) et autorise une **vidéo de secours** ([contexte-et-grille.md](../docs/00-cadrage/contexte-et-grille.md) § 3.3, § 3.4).

Références : [D13](../docs/decisions/D13-strategie-tests-charge.md) « Scénario de soutenance » ; [tests.md](../docs/processus/tests.md) § 8 ; [tools/README.md](../tools/README.md) ; [session-aws-3.md](../docs/processus/session-aws-3.md) (mêmes commandes, mêmes prérequis).

## 1. Ce que la démonstration doit prouver

| Preuve à l'écran | US | Critère |
|---|---|---|
| Site servi en HTTPS sur EKS, catalogue consultable sans compte | US-004, US-010 | C5, C3 |
| Article refusé pour « coordonnées détectées », corrigé, puis publié après contrôle | US-013, US-018, US-021 | C3, C8 |
| Notification du vendeur sur la décision de publication | US-028 | C2, C3 |
| Place de marché qui passe de 2 à plusieurs pods sous la charge (HPA) | US-016 | C5 |
| Contrôle qui passe à 2 consommateurs sous la vague de soumissions (KEDA) | US-026 | C5 |
| Pod supprimé de force au pic, remplaçant prêt, aucune erreur côté client | US-017 | C5 |
| Code de sortie k6 nul : seuils respectés | US-016 | C5, C6 |

## 2. Préparation

Le lab dure 4 h au plus ; `down.sh` doit être terminé avant « End Lab » ([tools/README.md](../tools/README.md)).

### J-1

- [ ] Répétition complète chronométrée sur AWS (D13 en prévoit deux) ; `up.sh --repetition-soutenance` si le seuil de coût G5 bloque.
- [ ] Vidéo de secours tournée et relue (§ 5.1).
- [ ] Captures de secours exportées (§ 5.2), ouvertes une fois hors ligne.
- [ ] Prérequis du poste : `k6 version`, Docker démarré, Node et npm, `kubectl`, Helm, profil `collector-lab` ([session-aws-3.md](../docs/processus/session-aws-3.md), « Avant de commencer »).

### H − 90 min

1. « Start Lab », noter l'heure de fin du compteur ; identifiants dans le profil `collector-lab`, jamais dans le chat ni le dépôt.
2. Depuis le réseau qui servira pendant la soutenance (l'ALB, l'API EKS et la limite de débit du tir sont réglés sur l'adresse du poste, D13) :
   `bash tools/up.sh --fin-lab HH:MM`
   Durée constatée : HTTPS 200 en 16 min (2026-11-20), en 24 min 42 s (2026-12-11, application complète) et en 41 min (2026-12-14, cible 45), puis contrôle après déploiement ([sessions.csv](../docs/mesures/sessions.csv) ; 25 à 35 min au total selon [session-aws-3.md](../docs/processus/session-aws-3.md)).
3. Catalogue garni : `bash tools/demo.sh --contexte collector --amorcage-seul` (200 articles par 20 vendeurs de test au tir du 2026-12-09).
4. `bash tools/status.sh` : session, temps restant, pods et HPA.

### H − 20 min : go / no-go (D13)

- [ ] `https://collector.qvl-project.com` répond en HTTPS 200 depuis le poste.
- [ ] Place de marché à 2 réplicas, Contrôle à 1, nœuds prêts.
- [ ] Comptes de démonstration de la session (vendeur A, admin) connus ; mots de passe générés au `up`, jamais versionnés (US-008 AC3).
- [ ] Grafana ouvert : `kubectl --context collector -n observabilite port-forward svc/supervision-grafana 3000:80` (mot de passe dans le Secret `grafana-admin`, [infra/observabilite/README.md](../infra/observabilite/README.md)).
- [ ] Vidéo de secours ouverte dans le lecteur, en pause sur la première image.

**Règle de bascule décidée d'avance** : HTTPS non vert à H − 20 min, ou aucune montée de pods 2 min après le début du tir → vidéo (D13).

### Fenêtres prêtes à l'écran

| Fenêtre | Contenu |
|---|---|
| Terminal 1 | Racine du dépôt, commande du tir tapée, non lancée |
| Navigateur, onglet 1 | Catalogue public `https://collector.qvl-project.com` |
| Navigateur, onglet 2 | Espace vendeur, vendeur A connecté, brouillon prêt avec une description qui contient une adresse email masquée (« … arobase … point fr ») |
| Navigateur, onglet 3 | Tableau de bord k6 `http://127.0.0.1:5665` (ouvert au lancement du tir) |
| Navigateur, onglet 4 | Grafana `http://127.0.0.1:3000` : réplicas, CPU, consommateurs et files KEDA, nœuds |

## 3. Scénario minuté

T0 = début de la diapo 13 (vers 9:00 de la présentation). Repères du tir tirés du tir du 2026-12-09 : vague et perte d'un pod à T + 4:40, fin du tir à T + 7:30, retour au repos à T + 8:30 ([evenements.md](../docs/mesures/charge/2026-12-09T1632Z-aws/evenements.md)).

| Temps | Action | Ce qu'on montre | Ce qu'on dit |
|---|---|---|---|
| 0:00 – 0:20 | Terminal 1 : `bash tools/demo.sh --contexte collector --source poste` | Le tir démarre ; suivi toutes les 5 s | « k6 tire depuis mon poste à travers l'ALB, comme un vrai visiteur : nominal, montée, pic, descente. Au pic, une vague de soumissions et la perte forcée d'un pod. » |
| 0:20 – 0:50 | Onglet 1 : catalogue sans compte, une fiche article | HTTPS, catalogue servi pendant la charge | « Visiteur anonyme : la consultation ne demande pas de compte. » |
| 0:50 – 1:50 | Onglet 2 : soumettre le brouillon avec l'email masqué | Statut « refusé », motif « coordonnées détectées » | « Le Contrôle est un service séparé, joint par RabbitMQ. Il détecte aussi les formes masquées. C'est la protection de la commission de 5 %. » |
| 1:50 – 2:40 | Corriger la description, soumettre de nouveau | « En contrôle », puis « publié » ; notification reçue dans l'espace vendeur | « Toute modification repasse au contrôle, sans seuil. La décision est diffusée à Interactions, qui notifie le vendeur. » |
| 2:40 – 3:30 | Onglet 4, Grafana ; onglet 3, k6 | Place de marché au-delà de 2 pods ; p95 et erreurs côté client | « Le HPA ajoute des pods sur la CPU : en session, 21 s entre le franchissement de la cible et le nouveau pod prêt. » |
| 3:30 – 4:30 | Grafana : file du Contrôle | Vague de soumissions : file qui monte, KEDA passe le Contrôle à 2 consommateurs | « Le Contrôle ne se met pas à l'échelle sur la CPU mais sur la longueur de sa file. » |
| 4:30 – 5:15 | Terminal 1 | Ligne « perte d'un pod : … supprimé de force », puis retour au nombre de pods prêts | « Un pod est tué au pic. En session : remplaçant en 9 s, 0 % d'erreurs sur 89 808 requêtes. » |
| 5:15 – 6:00 | Onglet 3, k6 | Taux d'erreurs, p95 | « Le verdict est automatique : le tir échoue si p95 ≥ 500 ms ou erreurs ≥ 1 %. » → diapo 14 |
| Diapo 14 (≈ 7:30) | Terminal 1 | Code de sortie k6 0, bilan par AC, retour au repos | « Les mesures sont archivées d'office dans `docs/mesures/charge/`. » |

Résultats du même tir joué depuis le poste en session AWS 3 (2026-12-11, [evenements.md](../docs/mesures/charge/2026-12-11T1400Z-aws/evenements.md)) : 89 707 requêtes, 203,6 req/s en moyenne, p95 101,3 ms, 0 % d'erreurs, code k6 0 ; Place de marché 2 → 6 réplicas, retour à 2 en 103 s ; Contrôle à 2 consommateurs 20 s après le seuil ; Interactions de 1 à 2 consommateurs pendant la vague ; pod perdu remplacé en 9 s. À remplacer par les valeurs du jour si le tir de la soutenance est archivé.

Segment facultatif, seulement en avance de plus de 45 s : connexion admin avec second facteur (OTP), écran « à vérifier ». Preuve OTP admin faite par l'API en session 3 (US-022 AC6, [identite-api-2026-12-11.txt](../docs/mesures/US-008/identite-api-2026-12-11.txt)) : à la première connexion, l'admin arrive sur l'écran d'enrôlement TOTP ; le parcours navigateur n'a pas été répété, ne pas l'improviser.

## 4. Incidents prévus pendant la démonstration

| Incident | Réponse immédiate | Repli |
|---|---|---|
| Pas de montée de pods 2 min après le lancement | Dire le seuil attendu, basculer | Vidéo, segment charge (§ 5.1) |
| Contrôle lent sous la vague : l'article reste « en contrôle » | Expliquer la file et KEDA ; revenir à l'onglet plus tard | Capture du refus et de la publication (§ 5.2) |
| Connexion vendeur refusée ou session expirée (jetons de 5 min, session de 8 h) | Se reconnecter une fois | Vidéo, segment parcours |
| Tir rouge (code de sortie non nul) | Montrer le seuil dépassé, ne pas le masquer | Tir du 2026-12-09 archivé (§ 5.2) |
| Réseau du lieu défaillant | Partage mobile (adresse différente : refus probable par l'ALB et la limite de débit) | Vidéo complète |

Ne jamais déboguer devant le jury : une tentative, puis le plan B.

## 5. Plan B

### 5.1 Vidéo de secours

- Tournée en J7 sur la répétition complète, même découpage que le § 3 : parcours vendeur (2 min 40), HPA et KEDA (1 min 50), perte d'un pod et bilan (1 min 30).
- Conservée **hors du dépôt** : les fichiers vidéo sont exclus par le `.gitignore` ([contexte-et-grille.md](../docs/00-cadrage/contexte-et-grille.md) § 5).
- Ce qu'elle doit montrer sans montage trompeur : horodatage visible du terminal, URL du site, code de sortie de k6.
- Emplacement et date de tournage : `[à renseigner après le tournage]`.

### 5.2 Preuves archivées, si AWS est indisponible

À ouvrir hors ligne, dans cet ordre. Chaque preuve est horodatée et masquée (compte, adresses, jetons).

| Segment | Preuve | Fichier |
|---|---|---|
| Charge, rapport client | Tableau de bord k6 exporté en HTML | `docs/mesures/charge/2026-12-09T1632Z-aws/catalogue-rapport.html` |
| Charge, chronologie | Amorçage, montée, vague, perte d'un pod, retour au repos, bilan par AC | `docs/mesures/charge/2026-12-09T1632Z-aws/evenements.md` |
| Charge, chiffres | p95, débit, erreurs de la consultation et de la vague | `docs/mesures/charge/2026-12-09T1632Z-aws/catalogue-resume.json`, `vague-resume.json` |
| Charge, côté serveur | Réplicas, CPU, files, nœuds, p95 (CSV Prometheus) | `docs/mesures/charge/2026-12-09T1632Z-aws/prometheus/` |
| Ajout de nœud | Cluster Autoscaler : nœud en 59 s, retour en 251 s | `docs/mesures/charge/2026-12-09T1646Z-aws-autoscaler/evenements.md` |
| Tir de la session 3 | Tir depuis le poste, KEDA d'Interactions, réservation pendant le tir | `docs/mesures/charge/2026-12-11T1400Z-aws/` (rapport HTML, `evenements.md`, `prometheus/`), `docs/mesures/US-016/tir-poste-2026-12-11.txt`, `docs/mesures/US-033/` |
| HTTPS et TLS | Redirection, TLS 1.0 et 1.1 refusés, HSTS | `docs/mesures/US-004/tls-20261209T1507Z.txt`, `tls-20261211T1309Z.txt` |
| Allumage et extinction | Phases horodatées, HTTPS 200 en 16 min puis en 24 min 42 s (2026-12-11), extinction « destroy 0, inventaire 0 » | `docs/mesures/sessions.csv`, `docs/mesures/US-004/up-2026-12-11.txt` |
| État en session | Temps restant, coût estimé (0,38 $/h), couche persistante | `docs/mesures/US-004/status-2026-12-09.txt` |
| Cloisonnement | 163 ok, 0 ko | `docs/mesures/US-006/cloisonnement-eks-2026-12-09.txt` |
| Livraison signée | Images vérifiées, Flux sans liaison de cluster ; empreinte non signée refusée ; retour arrière automatique | `docs/mesures/US-007/flux-eks-2026-12-09.txt`, `refus-non-signee-2026-12-11.txt`, `retour-arriere-2026-12-11.txt` |
| Observabilité | Contrôles verts, valeurs piégées masquées, alerte `.ecartes` | `docs/mesures/US-014-015/observabilite-aws-2026-12-09.txt`, `alerte-ecartes-aws-2026-12-09.txt` |
| Parcours navigateur | Playwright sur le site déployé : 21 tests verts (connexion, en-têtes, catalogue, photo et CSP, FR/EN, axe-core) | `docs/mesures/US-020/playwright-20261211T135229Z/rapport-html/index.html` |
| Parcours métier sans AWS | Rapports de test par AC (refus coordonnées, revalidation, contrôle fermé par défaut, notification) | `docs/rapports/tests/US-018-rapport-tests.md`, `US-021-…`, `US-024-…`, `US-028-…` |

Phrase de transition : « L'environnement AWS n'est pas disponible ; voici la même démonstration enregistrée le `[date]`, et les preuves brutes archivées dans le dépôt. »

## 6. Après la soutenance

1. `bash tools/down.sh`, au plus tard à l'heure limite affichée par `up.sh` ; 9 à 14 min constatées.
2. Vérifier l'inventaire vide (`bash tools/status.sh --strict`) et la ligne ajoutée à `docs/mesures/couts.csv`.
3. Archiver le tir de la soutenance s'il apporte une mesure nouvelle (branche dédiée, relecture du masquage).

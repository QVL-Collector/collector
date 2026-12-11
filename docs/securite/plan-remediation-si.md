# Plan de remédiation de la sécurité du parc du SI

| | |
|---|---|
| Statut | Proposé le 2026-12-11, à valider par Martin |
| Fonction | Sécurité |
| Critère servi | C8 : « Le plan de remédiation priorise les actions pour réduire les risques de sécurité critiques du parc applicatif du SI » |
| Sources | [contexte-et-grille.md](../00-cadrage/contexte-et-grille.md) § 2.2, § 2.3, § 6 point 1 ; [exigences-securite.md](exigences-securite.md) § 1.3 (échelle), § 5.3 (réglementaire), § 6.4 (hors POC), § 7.3 (méthode) ; [audit de sécurité J6](../audits/audit-securite-2026-12-09.md) § 6 (registre) ; [devsecops.md](../processus/devsecops.md) (délais de correction) |

Le parc couvert est celui que décrit le sujet : l'existant bureautique et web de Collector, et l'application Collector.shop. L'analyse de menaces de [exigences-securite.md](exigences-securite.md) excluait le SI bureautique, sauf comme vecteur vers les comptes privilégiés (§ 1.1) ; ce plan comble ce périmètre.

## Synthèse

- **10 actifs** existants (§ 1) et l'application Collector.shop.
- **16 risques** sur l'existant, cotés V × I avec l'échelle du § 1.3 d'exigences-securite.md : 4 Critiques, 5 Élevés, 7 Modérés dont un relevé en P2 pour non-conformité légale (§ 2).
- Les quatre risques critiques passent tous par un **compte** : prise de contrôle d'une boîte Microsoft 365, d'un compte administrateur Microsoft 365, du site WordPress, ou d'un poste qui détient les accès de production de Collector.shop. Le premier levier est donc l'authentification multifacteur partout, avant tout achat.
- **Court terme (30 jours)** : 12 actions, presque toutes sans coût de licence, qui ramènent trois des quatre risques critiques au niveau Faible ou Modéré et le quatrième (poste de développement) au niveau Élevé (§ 3.1).
- **Moyen terme (avant l'ouverture publique de la V1)** : gestion centralisée des postes, sauvegardes, conformité RGPD, réaction aux incidents (§ 3.2). Principal coût : le passage à Microsoft 365 Business Premium, de l'ordre de 760 € HT par an pour 7 utilisateurs (hypothèse tarifaire, § 4).
- **Long terme (3 à 12 mois)** : réseau propre ou isolé, test d'intrusion, exercices (§ 3.3).
- **Application Collector.shop** : les actions P1 et P2 viennent des écarts hors POC et du registre de l'audit J6 ; le paiement (M-PAY-02) reste la première d'entre elles (§ 3.4).

## 1. Inventaire du parc

Seuls les éléments du sujet sont repris ([contexte-et-grille.md](../00-cadrage/contexte-et-grille.md) § 2.3). Les colonnes « Données ou usage » et « État de sécurité » relèvent d'hypothèses, faute d'information dans le sujet : elles sont marquées **H**.

| ID | Actif (sujet) | Utilisateurs (sujet, § 2.2) | Données ou usage | État de sécurité |
|---|---|---|---|---|
| AS-01 | Microsoft 365 Business Standard : comptes et annuaire | 7 personnes | Identité de chaque salarié, porte d'entrée de tous les services Microsoft | **H** : authentification multifacteur non imposée ; un dirigeant administrateur global |
| AS-02 | Messagerie Exchange | 7 personnes | Échanges avec les partenaires (mairies, magasins, collectionneurs), factures, fournisseurs | **H** : enregistrements SPF, DKIM, DMARC non vérifiés |
| AS-03 | OneDrive, SharePoint, Teams (inclus dans l'offre) | 7 personnes | Documents de l'entreprise, données RH et administratives | **H** : liens de partage ouverts à tous autorisés (réglage par défaut) |
| AS-04 | Power BI | Dirigeants, marketing (**H**) | Tableaux de bord des salons et, demain, des ventes | **H** : publication sur le web non désactivée |
| AS-05 | Adobe Creative Cloud | Communication et marketing | Fichiers de marque, visuels | **H** : compte Adobe à mot de passe seul |
| AS-06 | 7 portables Windows 11 (dont ceux de l'équipe de développement) | Tous | Fichiers locaux, sessions ouvertes sur Microsoft 365, GitHub, AWS, Keycloak | **H** : non gérés de façon centralisée ; utilisateurs administrateurs locaux ; chiffrement de disque non vérifié |
| AS-07 | 1 Mac de conception graphique | Communication et marketing | Fichiers de marque, licence Adobe | **H** : non géré ; FileVault non vérifié |
| AS-08 | Wifi partagé de l'incubateur | Tous | Seul accès à Internet, partagé avec d'autres entreprises | Non maîtrisé par Collector (sujet) |
| AS-09 | Site vitrine WordPress chez un hébergeur français | Communication et marketing ; visiteurs | Image de marque, annonces des salons ; **H** : formulaire de contact ou d'inscription | **H** : extensions installées et rythme des mises à jour inconnus |
| AS-10 | Nom de domaine et DNS | Indirect : tous | Résolution du site vitrine, de la messagerie et, demain, de Collector.shop | **H** : géré chez l'hébergeur du site, compte à mot de passe seul |
| AS-11 | Application Collector.shop | Visiteurs, acheteurs, vendeurs, admin | Transactions, données personnelles | Analysée dans [exigences-securite.md](exigences-securite.md) ; écarts en § 6.4 et dans l'audit J6 |

Hypothèses générales, à confirmer par un état des lieux de deux heures (action C-01) :
- **H-1** : aucune personne n'est dédiée à la sécurité ; la fonction Sécurité est tenue par le Lead Developer, comme dans le reste du dossier.
- **H-2** : l'administration de Microsoft 365 et du site vitrine n'est confiée à aucun prestataire.
- **H-3** : les portables sont en édition Windows 11 Professionnel, qui permet BitLocker et la gestion par Intune. À défaut, le coût d'une mise à niveau s'ajoute.
- **H-4** : les portables voyagent sur les salons organisés dans plusieurs villes (activité historique décrite par le sujet, § 2.1).

## 2. Risques par actif

Échelle : [exigences-securite.md](exigences-securite.md) § 1.3 (V de 1 à 4, I de 1 à 4, risque = V × I ; Critique 12-16 → P1, Élevé 8-9 → P2, Modéré 4-6 → P3, Faible 1-3 → P4). Cotation du **risque brut**, à dire d'expert, en retenant l'état supposé du § 1. Règle reprise : une non-conformité légale est au moins P2.

| ID | Risque | Actifs | V | I | Brut | Prio. | Justification | Cible après actions |
|---|---|---|---|---|---|---|---|---|
| R-01 | Prise de contrôle d'une boîte Microsoft 365 par hameçonnage ou mot de passe réutilisé | AS-01, AS-02, AS-03 | 4 | 3 | 12 Critique | P1 | Attaque de masse automatisée ; donne les données de l'entreprise, les échanges partenaires et la réinitialisation des autres comptes par email | 1 × 3 = 3 Faible |
| R-02 | Prise de contrôle d'un compte administrateur global Microsoft 365 | AS-01 à AS-04 | 3 | 4 | 12 Critique | P1 | Compte du quotidien utilisé pour l'administration ; contrôle total du tenant, effacement des données | 1 × 4 = 4 Modéré |
| R-03 | Compromission du site WordPress par une extension vulnérable ou un compte faible : défiguration, code malveillant, redirection vers un faux Collector.shop | AS-09 | 4 | 3 | 12 Critique | P1 | Les extensions WordPress sont scannées en masse ; une page de la marque redirigée vers un faux paiement atteint la confiance au lancement de Collector.shop | 2 × 3 = 6 Modéré |
| R-04 | Compromission d'un poste de développement donnant accès aux comptes de production de Collector.shop (GitHub, AWS, admin Keycloak) | AS-06, AS-11 | 3 | 4 | 12 Critique | P1 | Sessions ouvertes et jetons sur le poste ; c'est le vecteur vers les comptes privilégiés retenu par exigences-securite.md § 1.1 | 2 × 4 = 8 Élevé, puis 1 × 4 = 4 Modéré à moyen terme |
| R-05 | Fraude au virement ou au faux fournisseur, par usurpation du domaine de messagerie | AS-02, AS-10 | 3 | 3 | 9 Élevé | P2 | Sans DMARC, un tiers peut envoyer des emails au nom du domaine ; trésorerie récente issue du financement participatif | 2 × 3 = 6 Modéré |
| R-06 | Détournement du nom de domaine ou modification des DNS | AS-10 | 2 | 4 | 8 Élevé | P2 | Compte du registraire à mot de passe seul (**H**) ; le domaine portera Collector.shop et sa messagerie | 1 × 4 = 4 Modéré |
| R-07 | Vol ou perte d'un portable non chiffré | AS-06, AS-07 | 3 | 3 | 9 Élevé | P2 | Déplacements sur les salons (H-4) ; données et sessions lisibles sans chiffrement | 3 × 1 = 3 Faible |
| R-08 | Rançongiciel ou maliciel sur un poste, propagé aux fichiers synchronisés | AS-06, AS-07, AS-03 | 3 | 3 | 9 Élevé | P2 | Postes non gérés, droits d'administrateur local (**H**) ; la synchronisation recopie les fichiers chiffrés | 2 × 2 = 4 Modéré |
| R-09 | Fuite de données personnelles du site vitrine (formulaire, base WordPress) | AS-09 | 3 | 3 | 9 Élevé | P2 | Conséquence fréquente de R-03 ; notification à la CNIL probable | 2 × 2 = 4 Modéré |
| R-10 | Absence de registre des traitements et de procédure de violation de données | Tous | 2 | 3 | 6 Modéré | P2 (légal) | RGPD art. 30 et 33 : non-conformité légale, relevée en P2 | 1 × 2 = 2 Faible |
| R-11 | Attaque d'un poste depuis le wifi partagé (partages réseau, services exposés, faux point d'accès) | AS-08, AS-06, AS-07 | 2 | 3 | 6 Modéré | P3 | Réseau partagé avec des entreprises inconnues ; flux applicatifs déjà en TLS, d'où V = 2 | 1 × 3 = 3 Faible |
| R-12 | Coupure du wifi de l'incubateur pendant une opération de production | AS-08, AS-11 | 3 | 2 | 6 Modéré | P3 | Accès unique non maîtrisé ; une extinction ou un déploiement interrompu laisse l'environnement dans un état incertain | 2 × 1 = 2 Faible |
| R-13 | Comptes non révoqués après un départ | AS-01, AS-05, AS-09, AS-11 | 2 | 3 | 6 Modéré | P3 | Recrutements annoncés (§ 2.2) : les mouvements vont augmenter | 1 × 3 = 3 Faible |
| R-14 | Partage excessif : lien OneDrive ouvert à tous, rapport Power BI publié sur le web | AS-03, AS-04 | 3 | 2 | 6 Modéré | P3 | Réglages par défaut permissifs ; un rapport de ventes publié devient public | 1 × 2 = 2 Faible |
| R-15 | Perte de données bureautiques sans sauvegarde indépendante (suppression malveillante, erreur, fin de rétention) | AS-02, AS-03 | 2 | 3 | 6 Modéré | P3 | La corbeille et la rétention de Microsoft 365 ne sont pas une sauvegarde | 1 × 3 = 3 Faible |
| R-16 | Compte Adobe ou Mac compromis : vol ou altération des fichiers de marque | AS-05, AS-07 | 2 | 2 | 4 Modéré | P3 | Cible moins exposée, impact limité à la marque | 1 × 2 = 2 Faible |

Décompte : 4 Critiques (R-01 à R-04), 5 Élevés (R-05 à R-09), 7 Modérés (R-10 à R-16), dont R-10 relevé en P2 pour non-conformité légale.

## 3. Mesures priorisées

Règle de tri ([exigences-securite.md](exigences-securite.md) § 7.3, point 4) : priorité d'abord ; à priorité égale, l'action qui réduit le plus de risque pour le moindre effort passe devant. Une action n'est close qu'une fois sa preuve de clôture vérifiée par la fonction Sécurité (§ 7.3, point 6).

Fonctions responsables (sujet, § 2.2) : **Dir.** dirigeants ; **Lead** Lead Developer, fonction Sécurité (H-1) ; **Dev** développeurs confirmés ; **Adm.** administratif et RH ; **Com.** communication et marketing. Les coûts sont détaillés au § 4.

### 3.1 Court terme : 30 jours

| ID | Risques | Prio. | Action | Responsable | Effort | Coût | Critère de clôture |
|---|---|---|---|---|---|---|---|
| C-01 | Tous | P1 | État des lieux de deux heures : confirmer ou corriger les hypothèses du § 1 (comptes administrateurs, extensions WordPress, édition de Windows, registraire) et mettre à jour ce plan | Lead | 0,5 j | 0 € | Hypothèses H-1 à H-4 et colonne « État » confirmées ou corrigées dans ce document |
| C-02 | R-01, R-02 | P1 | Imposer l'authentification multifacteur à tous les comptes Microsoft 365 (paramètres de sécurité par défaut, inclus dans l'offre) ; application d'authentification, pas de SMS pour les administrateurs | Lead | 0,5 j | 0 € | Rapport des méthodes d'authentification : 100 % des comptes inscrits |
| C-03 | R-02 | P1 | Séparer l'administration : deux comptes administrateurs dédiés, sans boîte aux lettres ni usage quotidien, protégés par clé de sécurité FIDO2 ; deux comptes de secours scellés (un dirigeant, le Lead) ; retrait du rôle d'administrateur global des comptes du quotidien | Lead, Dir. | 0,5 j | ≈ 200 € (4 clés) | Liste des rôles : 2 administrateurs globaux nominatifs + 2 de secours, aucun compte du quotidien |
| C-04 | R-04 | P1 | Authentification multifacteur par clé FIDO2 ou application sur GitHub (organisation), sur le compte AWS et sur la console d'administration Keycloak ; inventaire des jetons personnels sur les postes de développement et révocation des inutiles | Lead, Dev | 0,5 j | Inclus dans C-03 | Réglage « 2FA obligatoire » de l'organisation GitHub ; liste des jetons actifs revue et datée |
| C-05 | R-03, R-09 | P1 | WordPress : mises à jour du cœur, du thème et des extensions ; suppression des extensions et comptes inutilisés ; second facteur sur les comptes éditeurs et administrateurs ; mises à jour automatiques des correctifs de sécurité ; XML-RPC désactivé s'il n'est pas utilisé | Com., Lead | 1 j | 0 € | Tableau de bord WordPress sans mise à jour en attente ; liste des extensions avec justification ; comptes administrateurs ≤ 2 |
| C-06 | R-03 | P1 | Pare-feu applicatif devant le site : celui de l'hébergeur s'il en propose un, sinon une extension de sécurité reconnue ; limitation des tentatives de connexion | Com., Lead | 0,5 j | 0 à 20 €/mois | Tentatives répétées sur la page de connexion bloquées, constat daté |
| C-07 | R-05 | P2 | Publier SPF et DKIM pour Exchange Online, puis DMARC en mode observation (`p=none`) avec réception des rapports ; durcissement prévu en M-06. Ce domaine servira aussi aux emails de Collector.shop (ES-24) | Lead | 0,5 j | 0 € | Requêtes DNS montrant SPF, DKIM, DMARC ; premier rapport DMARC reçu |
| C-08 | R-06 | P2 | Registraire : second facteur, verrouillage du transfert, adresse de contact sur une boîte partagée et non personnelle, renouvellement automatique | Dir., Lead | 0,25 j | 0 € | Capture du compte : second facteur actif, domaine verrouillé |
| C-09 | R-07 | P2 | Activer BitLocker sur les portables Windows (H-3) et FileVault sur le Mac ; clés de récupération enregistrées dans Microsoft 365, pas sur le poste | Lead | 0,5 j | 0 € | 8 postes chiffrés, liste des clés de récupération sauvegardées |
| C-10 | R-08, R-11 | P2 | Sur chaque poste : mises à jour automatiques, Microsoft Defender actif, pare-feu en profil « Public » sur le wifi de l'incubateur, partages de fichiers désactivés, compte quotidien sans droits d'administrateur | Lead | 1 j | 0 € | Fiche par poste : version à jour, Defender actif, profil réseau Public, utilisateur standard |
| C-11 | R-01, R-05 | P2 | Sensibilisation de 1 h pour les 7 personnes : hameçonnage, fraude au virement (double validation par téléphone de tout changement de coordonnées bancaires), signalement d'un incident ; supports gratuits de Cybermalveillance.gouv.fr | Lead, Dir. | 0,5 j | 0 € | Feuille de présence ; règle de double validation écrite et diffusée |
| C-12 | R-14 | P3 | Restreindre les liens de partage OneDrive et SharePoint aux personnes de l'organisation ou nommées ; désactiver « Publier sur le web » dans Power BI | Lead | 0,25 j | 0 € | Captures des deux réglages |

Effet attendu à 30 jours : R-01, R-02 et R-03 passent de Critique à Faible ou Modéré ; R-04 passe à Élevé (8), le reste du chemin dépend de la gestion des postes (M-01).

### 3.2 Moyen terme : 1 à 3 mois, et avant l'ouverture publique de la V1

| ID | Risques | Prio. | Action | Responsable | Effort | Coût | Critère de clôture |
|---|---|---|---|---|---|---|---|
| M-01 | R-04, R-07, R-08 | P1 | Passer à Microsoft 365 Business Premium et inscrire les 8 postes dans Intune : conformité exigée (chiffrement, mises à jour, antivirus), accès conditionnel qui refuse Microsoft 365 depuis un poste non conforme, Defender for Business, mot de passe d'administrateur local géré (LAPS) | Lead, Dir. (budget) | 3 j | ≈ 760 € HT/an | Rapport Intune : 8 postes conformes ; refus constaté depuis un poste non inscrit |
| M-02 | R-04 | P1 | Postes de développement : accès à la production réservé aux postes conformes (M-01) ; secrets de production jamais stockés en clair sur le poste ; accès AWS et GitHub uniquement par sessions courtes | Lead, Dev | 1 j | 0 € | Revue des postes de développement : aucun secret de production en clair ; procédure écrite |
| M-03 | R-01, R-13 | P2 | Gestionnaire de mots de passe d'entreprise avec coffres partagés (comptes des fournisseurs, réseaux sociaux, registraire) | Lead | 0,5 j | ≈ 300 à 420 € HT/an | 7 comptes actifs ; plus aucun mot de passe partagé par email ou document |
| M-04 | R-10, R-09 | P2 | Socle RGPD de l'existant : registre des traitements (contacts partenaires, fichiers des salons, formulaire du site, RH) ; mentions d'information du site vitrine ; vérification des contrats de sous-traitance (hébergeur du site, Microsoft, Adobe) ; durées de conservation. Rejoint ES-26 pour Collector.shop | Dir., Adm. | 2 j | 0 € (juriste en option) | Registre daté et signé par un dirigeant ; mentions publiées sur le site |
| M-05 | R-10 | P2 | Procédure de réaction aux incidents d'une page : qui prévenir, comment isoler un compte ou un poste, contacts (Cybermalveillance.gouv.fr, hébergeur, Microsoft, CNIL), notification d'une violation de données sous 72 h, registre des violations | Lead, Dir. | 1 j | 0 € | Procédure publiée ; exercice sur table de 1 h réalisé |
| M-06 | R-05 | P2 | Durcir DMARC à `p=quarantine` puis `p=reject` après analyse des rapports ; règles anti-hameçonnage et désactivation du transfert automatique externe dans Exchange | Lead | 0,5 j | 0 € | Enregistrement DMARC en `p=reject` ; règle de transfert externe bloquée, constat daté |
| M-07 | R-13 | P3 | Procédure d'arrivée et de départ tenue par l'administratif : liste des comptes (Microsoft 365, Adobe, WordPress, GitHub, AWS, Keycloak, gestionnaire de mots de passe), révocation le jour du départ, revue trimestrielle | Adm., Lead | 0,5 j | 0 € | Liste de contrôle signée pour chaque mouvement ; première revue trimestrielle sans compte orphelin |
| M-08 | R-15 | P3 | Sauvegarde indépendante de Microsoft 365 (messagerie, OneDrive, SharePoint) et sauvegarde externalisée du site WordPress (fichiers et base) ; test de restauration | Lead | 1 j | ≈ 200 à 350 € HT/an + offre de l'hébergeur | Restauration réussie d'une boîte, d'un dossier et du site sur un environnement de test, datée |
| M-09 | R-12 | P3 | Accès de secours par routeur 4G ou 5G pour les opérations de production (allumage, extinction, déploiement) | Dir. | 0,25 j | ≈ 250 à 400 € HT/an | Extinction de l'environnement réalisée une fois depuis l'accès de secours |
| M-10 | R-16 | P3 | Second facteur sur les comptes Adobe ; Mac inscrit dans Intune (M-01) | Com., Lead | 0,25 j | 0 € | Mac conforme dans Intune ; second facteur actif sur Adobe |

### 3.3 Long terme : 3 à 12 mois

| ID | Risques | Prio. | Action | Responsable | Effort | Coût | Critère de clôture |
|---|---|---|---|---|---|---|---|
| L-01 | R-11, R-12 | P3 | Obtenir de l'incubateur un réseau isolé (SSID ou VLAN dédié, isolement des clients) ou installer un accès propre à Collector | Dir. | 1 j | 0 € à ≈ 600 € HT/an | Réseau dédié en service ; aucun poste tiers visible depuis un poste Collector, constat daté |
| L-02 | R-03, R-09 | P3 | Réévaluer le site vitrine : le réduire à un site statique sans base ni extension, ou confier sa maintenance de sécurité à l'hébergeur par contrat | Com., Dir. | 2 j | Selon option | Décision écrite ; mises à jour mensuelles prouvées pendant 3 mois |
| L-03 | R-01, R-05 | P3 | Exercice d'hameçonnage interne chaque semestre et rappel annuel de la sensibilisation | Lead | 0,5 j par exercice | 0 € | Taux de clic et de signalement mesurés et en baisse entre deux exercices |
| L-04 | Tous, AS-11 | P2 | Test d'intrusion externe de Collector.shop V1 et du site vitrine avant l'ouverture publique, puis chaque année | Dir., Lead | — | ≈ 5 000 à 15 000 € HT selon le périmètre | Rapport reçu ; constats critiques et élevés corrigés et revérifiés |
| L-05 | Tous | P3 | Revue annuelle de ce plan avec le guide d'hygiène de l'ANSSI comme liste de contrôle, et suivi du Secure Score de Microsoft 365 | Lead | 1 j par an | 0 € | Plan révisé et daté ; écarts restants inscrits au registre |

### 3.4 Application Collector.shop

Le détail est dans [exigences-securite.md](exigences-securite.md) (§ 4.12, § 6.4) et dans le registre de l'[audit J6](../audits/audit-securite-2026-12-09.md) (§ 6) ; ce tableau en reprend la priorisation pour avoir un seul plan. Priorité : P1 pour les risques critiques, P2 pour toute exigence Must non couverte (requise avant l'ouverture, § 5.1), P3 pour les constats Modérés ou Faibles.

| ID | Menaces ou constats | Exigences | Prio. | Action | Responsable | Échéance | Critère de clôture |
|---|---|---|---|---|---|---|---|
| A-01 | M-PAY-02 | ES-12, ES-14, ES-23 | P1 | Paiement par l'offre place de marché d'un prestataire agréé ; confirmation uniquement par notification signée, vérifiée et idempotente | Lead, Dev | Avant ouverture | Tests : notification non signée, montant altéré, rejeu refusés |
| A-02 | M-FRA-01, M-CHA-01 | ES-15, ES-16, ES-19 | P1 | Séquestre chez le prestataire ; filtrage des coordonnées dans le chat ; signalement et motivation des décisions | Lead, Dev | Avant ouverture | AC des US correspondantes verts ; scénario de fraude joué en recette |
| A-03 | M-BO-01 | ES-10, ES-20 | P1 | Nouvelle authentification avant les actions d'administration à fort impact ; back-office sur sa propre origine | Dev | Avant ouverture | Test : action sensible refusée sans nouvelle authentification |
| A-04 | M-ACC-02 | ES-04 | P1 | Maintenir les tests négatifs d'IDOR (BP5) sur chaque nouvelle route | Dev | Continu | Porte CI : route sans test négatif refusée en revue |
| A-05 | Écarts POC → V1 | ES-38, ES-02, ES-01, ES-30, ES-24, ES-26 | P2 | Identité d'exécution par service ; intermédiaire serveur à cookie `HttpOnly` ; TLS interne ; sauvegardes testées ; emails authentifiés (avec C-07, M-06) ; socle RGPD (avec M-04) | Lead, Dev | Avant ouverture | Preuves de la colonne « preuve » d'exigences-securite.md § 5.7 |
| A-06 | Chaîne d'approvisionnement | ES-32 ; dépôt public (D10) | P2 | Vérification des signatures par une admission dans le cluster ; dépôt privé | Lead | Avant ouverture | Image non signée refusée par le cluster, constat daté |
| A-07 | SEC-J6-02 | ES-05 | P3 | Contrôle outillé de la validation Sécurité datée des exceptions Trivy | Lead | Sprint suivant | Exception sans validation refusée par la CI |
| A-08 | SEC-J6-06, SEC-J6-07 | ES-17, ES-23 | P3 | Produire la preuve CloudWatch des URL présignées ; corriger le masquage de la preuve | Lead | Session AWS suivante | Preuves archivées dans `docs/mesures/` |

## 4. Coûts indicatifs

Ordres de grandeur en € HT, sur la base des tarifs publics relevés à la rédaction : **hypothèses à confirmer par devis**. L'effort interne est compté en jours, sans valorisation.

| Poste | Hypothèse | Coût annuel indicatif |
|---|---|---|
| Microsoft 365 Business Premium au lieu de Business Standard (M-01) | ≈ 9 € HT par utilisateur et par mois de différence, 7 utilisateurs | ≈ 760 € |
| Clés de sécurité FIDO2 (C-03, C-04) | 4 clés à ≈ 50 €, achat unique | ≈ 200 € (une fois) |
| Gestionnaire de mots de passe (M-03) | 3 à 5 € HT par utilisateur et par mois | ≈ 300 à 420 € |
| Sauvegarde Microsoft 365 (M-08) | 2 à 4 € HT par utilisateur et par mois | ≈ 200 à 350 € |
| Pare-feu applicatif du site (C-06) | Offre de l'hébergeur ou extension | 0 à 240 € |
| Accès 4G ou 5G de secours (M-09) | Routeur et forfait professionnel | ≈ 250 à 400 € |
| Test d'intrusion (L-04) | Périmètre Collector.shop V1 et site vitrine | ≈ 5 000 à 15 000 € (une fois par an) |
| **Total hors test d'intrusion** | | **≈ 1 700 à 2 400 € la première année** |

Le court terme (§ 3.1) ne coûte que les clés FIDO2 et, le cas échéant, le pare-feu du site : trois des quatre risques critiques sont ramenés à Faible ou Modéré pour moins de 500 €, le quatrième exige la gestion des postes (M-01). Effort interne total : ≈ 6,5 j à court terme, ≈ 10 j à moyen terme.

## 5. Indicateurs de suivi

Relevés par la fonction Sécurité à chaque fin de sprint, avec l'audit de sécurité ([devsecops.md](../processus/devsecops.md)), et présentés aux dirigeants une fois par mois.

| Indicateur | Source | Cible | Échéance |
|---|---|---|---|
| Comptes Microsoft 365 avec authentification multifacteur | Rapport des méthodes d'authentification | 100 % | 30 jours |
| Administrateurs globaux | Liste des rôles Microsoft 365 | 2 nominatifs + 2 de secours, aucun compte du quotidien | 30 jours |
| Postes chiffrés et conformes | C-09, puis rapport Intune (M-01) | 8 sur 8 | 30 jours (chiffrement), 3 mois (conformité) |
| Mises à jour WordPress en attente | Tableau de bord WordPress | 0 ; correctif de sécurité appliqué sous 7 jours, sous 48 h s'il est critique | En continu dès 30 jours |
| Politique DMARC | Enregistrement DNS, rapports agrégés | `p=reject` sans perte d'emails légitimes | 3 mois |
| Comptes orphelins | Revue trimestrielle (M-07) | 0 | Chaque trimestre |
| Délai de révocation au départ | Liste de contrôle M-07 | Jour du départ | Chaque mouvement |
| Test de restauration | M-08 | 1 réussi par trimestre | 3 mois |
| Taux de clic à l'exercice d'hameçonnage | L-03 | En baisse d'un exercice à l'autre | 6 mois |
| Secure Score Microsoft 365 | Portail Microsoft 365 Defender | En hausse ; écarts restants justifiés | Mensuel |
| Actions du plan closes avec preuve | Ce document | 100 % des P1 à 30 jours, des P2 avant l'ouverture | Fin de chaque sprint |

## 6. Cadre de référence

- **ANSSI, guide d'hygiène informatique** : les actions suivent ses chapitres « Sensibiliser et former » (C-11, L-03), « Connaître le système d'information » (C-01, inventaire), « Authentifier et contrôler les accès » (C-02 à C-04, M-03, M-07), « Sécuriser les postes » (C-09, C-10, M-01), « Sécuriser le réseau » (C-10, L-01), « Sécuriser l'administration » (C-03, M-02), « Gérer le nomadisme » (C-09, M-01), « Maintenir le système d'information à jour » (C-05, C-10), « Superviser, auditer, réagir » (M-05, L-04, L-05). Pour une structure de 7 personnes, le guide de l'ANSSI « La cybersécurité pour les TPE/PME en treize questions » est la porte d'entrée la plus adaptée.
- **RGPD** (lecture minimale, à confirmer avec un juriste, comme au § 5.3 d'exigences-securite.md) : sécurité des traitements (art. 32 : C-02, C-09, M-01, M-08) ; registre des traitements (art. 30 : l'exemption des structures de moins de 250 personnes ne vaut pas pour des traitements réguliers comme les fichiers de partenaires ou le formulaire du site, M-04) ; sous-traitants (art. 28 : M-04) ; notification d'une violation à la CNIL sous 72 h (art. 33 : M-05).
- **Cybermalveillance.gouv.fr** : supports de sensibilisation (C-11) et assistance en cas d'incident (M-05).

## 7. Limites et révision

- La cotation est à dire d'expert sur un état supposé ; l'état des lieux C-01 peut faire baisser ou monter des risques, et le plan sera révisé en conséquence.
- Les coûts sont des ordres de grandeur ; aucun devis n'a été demandé.
- Le sujet ne décrit ni les contrats avec l'hébergeur du site, ni les conditions du wifi de l'incubateur : L-01 et L-02 dépendent de ces tiers.
- Révision : après C-01, à chaque audit de fin de sprint, puis une fois par an (L-05).

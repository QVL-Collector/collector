# Tri des constats de sécurité SonarQube Cloud (2026-12-28)

> Première analyse SonarQube Cloud de `main` (complément de [D12](../decisions/D12-indicateurs-qualite.md) du 2026-12-28).
> Fonction rédactrice : Sécurité. Validation : Martin.

25 constats de sécurité relevés par Martin dans la première analyse (liste copiée du tableau de bord, peut-être incomplète). Aucun ne révèle de vulnérabilité exploitable : 5 portent sur des jeux d'essai, 20 sur des choix déjà décidés et documentés pour le POC.

## 1. Faux positifs : jeux d'essai (5 constats, exclus de l'analyse)

| Sévérité | Fichier | Constat | Pourquoi c'est un faux positif |
|---|---|---|---|
| Bloquant | `tools/tests/masquage-preuves.sh` | Jeton Bearer dans le code | Valeur factice : le test vérifie que le masquage la remplace par `<jeton>` |
| Bloquant | `tools/tests/relire-rapports.sh` | Mot de passe PostgreSQL dans le code | Valeur factice : le test vérifie que la relecture des rapports la détecte |
| Élevé (2) | `tools/ci/semgrep/regles.go` | Validation TLS désactivée | Jeu d'essai des règles Semgrep : le fichier contient exprès le code interdit, pour prouver que la règle le signale |

Traitement : `tools/tests/**` et `tools/ci/semgrep/**` sont ajoutés à `sonar.exclusions`. Ces dossiers ne contiennent que des essais et ne sont jamais déployés.

## 2. Choix assumés du POC (20 constats : 4 corrigés, 16 à marquer « Accepted » dans SonarQube)

| Sévérité | Fichier | Constat | Décision et raison | Cible V1 |
|---|---|---|---|---|
| Bloquant | `infra/ephemere/eks.tf` | Adresse IP publique non interdite explicitement sur les nœuds | Les nœuds sont dans des sous-réseaux privés, `map_public_ip_on_launch = false` (`reseau.tf`) : aucun nœud ne reçoit d'adresse publique ([D03](../decisions/D03-hebergement-orchestration.md), MS2) | Inchangé |
| Moyen (4) | `front.yaml`, `identite.yaml`, `statefulset.yaml` du canal, `base-locale.yaml` | Pas de limite de stockage éphémère sur le conteneur | **Corrigé le 2026-12-28** : demande et limite `ephemeral-storage` posées sur chaque conteneur du chart applicatif, du canal et de la base locale, dimensionnées au-dessus de la somme des volumes `emptyDir` | Vérifier la limite sous charge à la prochaine session AWS |
| Moyen | `infra/ephemere/alb.tf` | Journaux d'accès de l'ALB absents | Environnement détruit à chaque session ; les journaux applicatifs et d'audit partent vers CloudWatch ([D09](../decisions/D09-observabilite.md)) | Journaux d'accès vers S3 |
| Moyen | `infra/ephemere/rds.tf` | Rétention des sauvegardes à 0 | Données fictives, base recréée à chaque session ([D07](../decisions/D07-donnees.md)) | Sauvegardes et restauration testée |
| Moyen (4) | `publier.sh`, `secrets.sh`, `semgrep.sh`, `trivy.sh` | Dossier `rapports` en écriture pour tous | Exécuteur de CI jetable ; les outils tournent en conteneur sous un autre utilisateur et doivent y écrire leurs rapports | Inchangé |
| Faible (10) | gabarits du chart, `kubernetes.sh`, `controle-apres-deploiement.sh` | Protocole en clair (HTTP) | Trafic interne au cluster, cloisonné par les politiques réseau, ou redirection de port vers `localhost` ; TLS terminé à l'ALB ([D08](../decisions/D08-exposition-tls-domaine.md)) | TLS interne (maillage de services) |

La limite de stockage éphémère, seul constat corrigeable et vérifiable sans environnement allumé, est corrigée (rendu Helm des quatre jeux de valeurs vérifié). Elle n'a pas encore été éprouvée sur un cluster : à contrôler à la prochaine session. Les 16 autres constats restent des choix assumés ; les corriger demanderait de modifier l'infrastructure AWS ou la CI sans pouvoir le vérifier avant la soutenance.

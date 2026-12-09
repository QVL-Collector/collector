# Tir du 2026-12-07T1043Z (profil k3d, source cluster, perte pod, vague oui)

Débits : nominal 5 req/s, pic 60 req/s ; paliers 20s, 30s, 30s, 3m, 20s, 20s ; vague 20/s pendant 90s.

- 10:44:11Z : amorçage : 60 articles soumis par 10 vendeurs de test
- 10:44:12Z : catalogue garni : 32 articles publiés
- 10:44:32Z : tir de consultation lancé dans le cluster (Job tir-catalogue-104420), tableau de bord k6 : http://<ip>:5665
- 10:45:59Z : vague de soumissions : 20 soumissions/s pendant 90s, un vendeur par utilisateur virtuel (10)
- 10:46:36Z : perte d'un pod : place-de-marche-57b969cbbf-85pcn supprimé de force (4 pods avant)
- 10:46:40Z : perte d'un pod : remplaçant prêt en 5 s (X10 : 60 s au plus)
- 10:49:37Z : tir de consultation terminé, code de sortie k6 0 (seuils respectés)
- 10:49:38Z : vague de soumissions terminée, code de sortie k6 0
- 10:49:38Z : attente du retour au repos (Place de marché 2 réplicas, Contrôle et Interactions 1), 6 min au plus
- 10:54:26Z : repos atteint 287 s après la fin du tir

# Tir du 2026-12-07T1331Z (profil k3d, source cluster, perte pod, vague oui)

Débits : nominal 5 req/s, pic 60 req/s ; paliers 20s, 30s, 30s, 2m, 20s, 20s ; vague 40/s pendant 90s.

- 13:32:27Z : amorçage : 60 articles soumis par 10 vendeurs de test
- 13:32:28Z : catalogue garni : 43 articles publiés
- 13:32:42Z : tir de consultation lancé dans le cluster (Job tir-catalogue-133235), tableau de bord k6 : http://<ip>:5665
- 13:34:20Z : vague de soumissions : 40 soumissions/s pendant 90s, un vendeur par utilisateur virtuel (10)
- 13:34:25Z : perte d'un pod : place-de-marche-744cb774b6-5zj2q supprimé de force (2 pods prêts)
- 13:34:29Z : perte d'un pod : retour à 2 pods prêts en 4 s (X10 : 60 s au plus)
- 13:36:47Z : tir de consultation terminé, code de sortie k6 0 (seuils respectés)
- 13:36:47Z : vague de soumissions terminée, code de sortie k6 99
- 13:36:48Z : attente du retour au repos (Place de marché 1 réplicas, Contrôle et Interactions 1), 6 min au plus
- 13:41:46Z : repos atteint 297 s après la fin du tir

## Bilan

| Mesure | Valeur | Attendu |
|---|---|---|
| Place de marché au repos | 1 réplicas | 2 (AWS) |
| CPU ≥ cible du HPA (70 %) → nouveau pod prêt | 0 s | ≤ 90 s (US-016 AC2) |
| Place de marché au plus | 2 réplicas | ≤ 6 (US-016 AC2) |
| Retour à 1 réplicas après le tir | 296 s | ≤ 10 min (US-016 AC3) |
| Contrôle : seuil KEDA franchi → 2 consommateurs prêts | non observé | ≤ 60 s (US-026 AC1) |
| Contrôle au plus | 1 consommateurs | ≤ 3 (US-026 AC1) |
| Contrôle de retour à 1 | non observé | après refroidissement (US-026 AC2) |
| Interactions : seuil KEDA franchi → 2 consommateurs prêts | non observé | ≤ 60 s (US-033 AC2) |
| Interactions au plus | 1 consommateurs | ≤ 2 |
| Nœuds prêts au plus | 4 | ≤ 4 |
| Pods non planifiables au plus | 0 | 0 hors drain |

Résumé k6 de la consultation : `catalogue-resume.json` ; rapport HTML : `catalogue-rapport.html`.
- 13:42:27Z : limite de débit du tir retirée (tirAdresse vide), Place de marché redéployée avec la limite nominale
- 13:42:37Z : US-027 AC5 : test de limitation rejoué après le tir, 429 à la requête 11 (limite nominale rétablie)

# Tir du 2026-12-09T1632Z (profil aws, source cluster, perte pod, vague oui)

Débits : nominal 30 req/s, pic 300 req/s ; paliers 20s, 1m, 1m, 4m, 30s, 30s ; vague 30/s pendant 2m.

- 16:35:19Z : amorçage : 200 articles soumis par 20 vendeurs de test
- 16:35:29Z : catalogue garni : 200 articles publiés
- 16:36:06Z : tir de consultation lancé dans le cluster (Job tir-catalogue-163553), tableau de bord k6 : http://<ip>:5665
- 16:40:45Z : vague de soumissions : 30 soumissions/s pendant 2m, un vendeur par utilisateur virtuel (20)
- 16:40:54Z : perte d'un pod : place-de-marche-84569ff6c6-627lv supprimé de force (5 pods prêts)
- 16:41:00Z : perte d'un pod : retour à 5 pods prêts en 9 s (X10 : 60 s au plus)
- 16:43:37Z : tir de consultation terminé, code de sortie k6 0 (seuils respectés)
- 16:43:37Z : vague de soumissions terminée, code de sortie k6 0
- 16:43:40Z : attente du retour au repos (Place de marché 2 réplicas, Contrôle et Interactions 1), 10 min au plus
- 16:44:34Z : repos atteint 53 s après la fin du tir

## Bilan

| Mesure | Valeur | Attendu |
|---|---|---|
| Place de marché au repos | 2 réplicas | 2 (AWS) |
| CPU ≥ cible du HPA (70 %) → nouveau pod prêt | 21 s | ≤ 90 s (US-016 AC2) |
| Place de marché au plus | 6 réplicas | ≤ 6 (US-016 AC2) |
| Retour à 2 réplicas après le tir | 61 s | ≤ 10 min (US-016 AC3) |
| Contrôle : seuil KEDA franchi → 2 consommateurs prêts | 0 s (61 s après le début de la vague) | ≤ 60 s (US-026 AC1) |
| Contrôle au plus | 2 consommateurs | ≤ 3 (US-026 AC1) |
| Contrôle de retour à 1 | 4 s après la fin du tir | après refroidissement (US-026 AC2) |
| Interactions : seuil KEDA franchi → 2 consommateurs prêts | non observé | ≤ 60 s (US-033 AC2) |
| Interactions au plus | 1 consommateurs | ≤ 2 |
| Nœuds prêts au plus | 3 | ≤ 4 |
| Pods non planifiables au plus | 0 | 0 hors drain |

Résumé k6 de la consultation : `catalogue-resume.json` ; rapport HTML : `catalogue-rapport.html`.
- 16:45:05Z : limite de débit du tir retirée (tirAdresse vide), Place de marché redéployée avec la limite nominale
- 16:45:49Z : US-027 AC5 : test de limitation rejoué après le tir, 429 à la requête 38 (limite nominale rétablie)

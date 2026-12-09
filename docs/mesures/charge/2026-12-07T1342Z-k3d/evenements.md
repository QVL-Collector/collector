# Tir du 2026-12-07T1342Z (profil k3d, source cluster, perte aucune, vague oui)

Débits : nominal 5 req/s, pic 60 req/s ; paliers 20s, 30s, 30s, 2m, 20s, 20s ; vague 40/s pendant 2m.

- 13:43:54Z : tir de consultation lancé dans le cluster (Job tir-catalogue-134349), tableau de bord k6 : http://<ip>:5665
- 13:45:33Z : vague de soumissions : 40 soumissions/s pendant 2m, un vendeur par utilisateur virtuel (10)
- 13:47:57Z : tir de consultation terminé, code de sortie k6 0 (seuils respectés)
- 13:47:57Z : vague de soumissions terminée, code de sortie k6 0
- 13:47:58Z : attente du retour au repos (Place de marché 1 réplicas, Contrôle et Interactions 1), 6 min au plus
- 13:53:04Z : repos atteint 306 s après la fin du tir

## Bilan

| Mesure | Valeur | Attendu |
|---|---|---|
| Place de marché au repos | 1 réplicas | 2 (AWS) |
| CPU ≥ cible du HPA (70 %) → nouveau pod prêt | 7 s | ≤ 90 s (US-016 AC2) |
| Place de marché au plus | 2 réplicas | ≤ 6 (US-016 AC2) |
| Retour à 1 réplicas après le tir | 300 s | ≤ 10 min (US-016 AC3) |
| Contrôle : seuil KEDA franchi → 2 consommateurs prêts | 7 s (31 s après le début de la vague) | ≤ 60 s (US-026 AC1) |
| Contrôle au plus | 3 consommateurs | ≤ 3 (US-026 AC1) |
| Contrôle de retour à 1 | 37 s après la fin du tir | après refroidissement (US-026 AC2) |
| Interactions : seuil KEDA franchi → 2 consommateurs prêts | 7 s (31 s après le début de la vague) | ≤ 60 s (US-033 AC2) |
| Interactions au plus | 2 consommateurs | ≤ 2 |
| Nœuds prêts au plus | 4 | ≤ 4 |
| Pods non planifiables au plus | 0 | 0 hors drain |

Résumé k6 de la consultation : `catalogue-resume.json` ; rapport HTML : `catalogue-rapport.html`.
- 13:53:45Z : limite de débit du tir retirée (tirAdresse vide), Place de marché redéployée avec la limite nominale
- 13:53:55Z : US-027 AC5 : test de limitation rejoué après le tir, 429 à la requête 12 (limite nominale rétablie)

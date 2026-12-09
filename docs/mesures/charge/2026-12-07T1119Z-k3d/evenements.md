# Tir du 2026-12-07T1119Z (profil k3d, source cluster, perte aucune, vague oui)

Débits : nominal 5 req/s, pic 60 req/s ; paliers 20s, 30s, 30s, 2m, 20s, 20s ; vague 40/s pendant 2m.

- 11:19:52Z : amorçage : 60 articles soumis par 10 vendeurs de test
- 11:19:54Z : catalogue garni : 48 articles publiés
- 11:20:04Z : tir de consultation lancé dans le cluster (Job tir-catalogue-112001), tableau de bord k6 : http://<ip>:5665
- 11:21:43Z : vague de soumissions : 40 soumissions/s pendant 2m, un vendeur par utilisateur virtuel (10)
- 11:24:07Z : tir de consultation terminé, code de sortie k6 0 (seuils respectés)
- 11:24:08Z : vague de soumissions terminée, code de sortie k6 0
- 11:24:08Z : attente du retour au repos (Place de marché 2 réplicas, Contrôle et Interactions 1), 6 min au plus
- 11:25:10Z : repos atteint 62 s après la fin du tir

## Bilan

| Mesure | Valeur | Attendu |
|---|---|---|
| Place de marché au repos | 2 réplicas | 2 (AWS) |
| HPA : seuil franchi → nouveau pod prêt | 0 s | ≤ 90 s (US-016 AC2) |
| Place de marché au plus | 4 réplicas | ≤ 6 (US-016 AC2) |
| Retour à 2 réplicas après le tir | 58 s | ≤ 10 min (US-016 AC3) |
| Contrôle : vague → 2 consommateurs prêts | 17 s | ≤ 60 s (US-026 AC1) |
| Contrôle au plus | 3 consommateurs | ≤ 3 (US-026 AC1) |
| Contrôle de retour à 1 | 39 s après la fin du tir | après refroidissement (US-026 AC2) |
| Interactions : vague → 2 consommateurs prêts | 107 s | ≤ 60 s (US-033 AC2) |
| Interactions au plus | 2 consommateurs | ≤ 2 |
| Nœuds prêts au plus | 4 | ≤ 4 |
| Pods non planifiables au plus | 0 | 0 hors drain |

Résumé k6 de la consultation : `catalogue-resume.json` ; rapport HTML : `catalogue-rapport.html`.

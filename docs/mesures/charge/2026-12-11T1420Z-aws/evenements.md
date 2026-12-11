# Tir du 2026-12-11T1420Z (profil aws, source cluster, perte aucune, vague non)

Débits : nominal 30 req/s, pic 300 req/s ; paliers 20s, 1m, 1m, 4m, 30s, 30s ; vague 30/s pendant 2m.

- 14:21:14Z : tir de consultation lancé dans le cluster (Job tir-catalogue-142054), tableau de bord k6 : http://<ip>:5665
- 14:28:39Z : tir de consultation terminé, code de sortie k6 0 (seuils respectés)
- 14:28:41Z : attente du retour au repos (Place de marché 2 réplicas, Contrôle et Interactions 1), 10 min au plus
- 14:29:22Z : repos atteint 41 s après la fin du tir

## Bilan

| Mesure | Valeur | Attendu |
|---|---|---|
| Place de marché au repos | 2 réplicas | 2 (AWS) |
| CPU ≥ cible du HPA (70 %) → nouveau pod prêt | 0 s | ≤ 90 s (US-016 AC2) |
| Place de marché au plus | 5 réplicas | ≤ 6 (US-016 AC2) |
| Retour à 2 réplicas après le tir | 44 s | ≤ 10 min (US-016 AC3) |
| Contrôle : seuil KEDA franchi → 2 consommateurs prêts | non observé | ≤ 60 s (US-026 AC1) |
| Contrôle au plus | 1 consommateurs | ≤ 3 (US-026 AC1) |
| Contrôle de retour à 1 | non observé | après refroidissement (US-026 AC2) |
| Interactions : seuil KEDA franchi → 2 consommateurs prêts | non observé | ≤ 60 s (US-033 AC2) |
| Interactions au plus | 1 consommateurs | ≤ 2 |
| Nœuds prêts au plus | 3 | ≤ 4 |
| Pods non planifiables au plus | 0 | 0 hors drain |

Résumé k6 de la consultation : `catalogue-resume.json` ; rapport HTML : `catalogue-rapport.html`.

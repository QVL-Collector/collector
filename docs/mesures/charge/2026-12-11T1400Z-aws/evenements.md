# Tir du 2026-12-11T1400Z (profil aws, source poste, perte pod, vague oui)

Débits : nominal 30 req/s, pic 300 req/s ; paliers 20s, 1m, 1m, 4m, 30s, 30s ; vague 30/s pendant 2m.

- 14:01:25Z : tir de consultation lancé depuis le poste, tableau de bord k6 : http://<ip>:5665
- 14:06:59Z : vague de soumissions : 30 soumissions/s pendant 2m, un vendeur par utilisateur virtuel (20)
- 14:07:11Z : perte d'un pod : place-de-marche-5f67b94768-dzgs9 supprimé de force (5 pods prêts)
- 14:07:17Z : perte d'un pod : retour à 5 pods prêts en 9 s (X10 : 60 s au plus)
- 14:08:52Z : tir de consultation terminé, code de sortie k6 0 (seuils respectés)
- 14:09:01Z : vague de soumissions terminée, code de sortie k6 0
- 14:09:11Z : attente du retour au repos (Place de marché 2 réplicas, Contrôle et Interactions 1), 10 min au plus
- 14:11:06Z : repos atteint 120 s après la fin du tir

## Bilan

| Mesure | Valeur | Attendu |
|---|---|---|
| Place de marché au repos | 2 réplicas | 2 (AWS) |
| CPU ≥ cible du HPA (70 %) → nouveau pod prêt | 0 s | ≤ 90 s (US-016 AC2) |
| Place de marché au plus | 6 réplicas | ≤ 6 (US-016 AC2) |
| Retour à 2 réplicas après le tir | 103 s | ≤ 10 min (US-016 AC3) |
| Contrôle : seuil KEDA franchi → 2 consommateurs prêts | 20 s (47 s après le début de la vague) | ≤ 60 s (US-026 AC1) |
| Contrôle au plus | 2 consommateurs | ≤ 3 (US-026 AC1) |
| Contrôle de retour à 1 | 56 s après la fin du tir | après refroidissement (US-026 AC2) |
| Interactions : seuil KEDA franchi → 2 consommateurs prêts | 0 s (67 s après le début de la vague) | ≤ 60 s (US-033 AC2) |
| Interactions au plus | 2 consommateurs | ≤ 2 |
| Nœuds prêts au plus | 3 | ≤ 4 |
| Pods non planifiables au plus | 0 | 0 hors drain |

Résumé k6 de la consultation : `catalogue-resume.json` ; rapport HTML : `catalogue-rapport.html`.
- 14:11:51Z : limite de débit du tir retirée (tirAdresse vide), Place de marché redéployée avec la limite nominale
- 14:12:36Z : US-027 AC5 : test de limitation rejoué après le tir, 429 à la requête 40 (limite nominale rétablie)

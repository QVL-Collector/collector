# Tir du 2026-12-17T0900Z (profil aws, source poste, perte pod, vague oui)

Débits : nominal 30 req/s, pic 300 req/s ; paliers 20s, 1m, 1m, 4m, 30s, 30s ; vague 30/s pendant 2m.

- 09:01:55Z : tir de consultation lancé depuis le poste, tableau de bord k6 : http://<ip>:5665
- 09:08:42Z : vague de soumissions : 30 soumissions/s pendant 2m, un vendeur par utilisateur virtuel (20)
- 09:08:56Z : perte d'un pod : place-de-marche-78497f9d9f-2tdhc supprimé de force (5 pods prêts)
- 09:09:04Z : perte d'un pod : retour à 5 pods prêts en 11 s (X10 : 60 s au plus)
- 09:09:48Z : tir de consultation terminé, code de sortie k6 0 (seuils respectés)
- 09:10:47Z : vague de soumissions terminée, code de sortie k6 0
- 09:10:50Z : attente du retour au repos (Place de marché 2 réplicas, Contrôle et Interactions 1), 10 min au plus
- 09:12:01Z : repos atteint 72 s après la fin du tir

## Bilan

| Mesure | Valeur | Attendu |
|---|---|---|
| Place de marché au repos | 2 réplicas | 2 (AWS) |
| CPU ≥ cible du HPA (70 %) → nouveau pod prêt | 22 s | ≤ 90 s (US-016 AC2) |
| Place de marché au plus | 5 réplicas | ≤ 6 (US-016 AC2) |
| Retour à 2 réplicas après le tir | 133 s | ≤ 10 min (US-016 AC3) |
| Contrôle : seuil KEDA franchi → 2 consommateurs prêts | 0 s (80 s après le début de la vague) | ≤ 60 s (US-026 AC1) |
| Contrôle au plus | 2 consommateurs | ≤ 3 (US-026 AC1) |
| Contrôle de retour à 1 | 68 s après la fin du tir | après refroidissement (US-026 AC2) |
| Interactions : seuil KEDA franchi → 2 consommateurs prêts | 0 s (30 s après le début de la vague) | ≤ 60 s (US-033 AC2) |
| Interactions au plus | 2 consommateurs | ≤ 2 |
| Nœuds prêts au plus | 3 | ≤ 4 |
| Pods non planifiables au plus | 0 | 0 hors drain |

Résumé k6 de la consultation : `catalogue-resume.json` ; rapport HTML : `catalogue-rapport.html`.
- 09:12:46Z : limite de débit du tir retirée (tirAdresse vide), Place de marché redéployée avec la limite nominale
- 09:13:17Z : US-027 AC5 : test de limitation rejoué après le tir, 28 réponses 429 sur 60 requêtes en rafale (limite nominale rétablie)

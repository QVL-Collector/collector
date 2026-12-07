# Tir du 2026-12-07T1055Z (profil k3d, source cluster, perte noeud, vague oui)

Débits : nominal 5 req/s, pic 500 req/s ; paliers 20s, 30s, 30s, 3m, 20s, 20s ; vague 40/s pendant 90s.

- 10:55:53Z : tir de consultation lancé dans le cluster (Job tir-catalogue-105551), tableau de bord k6 : http://<ip>:5665
- 10:57:56Z : vague de soumissions : 40 soumissions/s pendant 90s, un vendeur par utilisateur virtuel (10)
- 10:57:59Z : perte d'un nœud : drain de k3d-collector-us016-server-0 (évictions, budget d'interruption respecté)
- 10:58:10Z : perte d'un nœud : k3d-collector-us016-server-0 vidé en 11 s ; refus du budget pendant le drain : 0
- 11:00:59Z : tir de consultation terminé, code de sortie k6 0 (seuils respectés)
- 11:01:00Z : vague de soumissions terminée, code de sortie k6 ?
- 11:01:01Z : nœud k3d-collector-us016-server-0 remis en service
- 11:01:02Z : attente du retour au repos (Place de marché 2 réplicas, Contrôle et Interactions 1), 6 min au plus
- 11:02:15Z : repos atteint 73 s après la fin du tir

## Bilan

| Mesure | Valeur | Attendu |
|---|---|---|
| Place de marché au repos | 2 réplicas | 2 (AWS) |
| HPA : seuil franchi → nouveau pod prêt | 9 s | ≤ 90 s (US-016 AC2) |
| Place de marché au plus | 4 réplicas | ≤ 6 (US-016 AC2) |
| Retour à 2 réplicas après le tir | 70 s | ≤ 10 min (US-016 AC3) |
| Contrôle : vague → 2 consommateurs prêts | non observé | ≤ 60 s (US-026 AC1) |
| Contrôle au plus | 1 consommateurs | ≤ 3 (US-026 AC1) |
| Contrôle de retour à 1 | non observé | après refroidissement (US-026 AC2) |
| Interactions : vague → 2 consommateurs prêts | non observé | ≤ 60 s (US-033 AC2) |
| Interactions au plus | 1 consommateurs | ≤ 2 |
| Nœuds prêts au plus | 4 | ≤ 4 |
| Pods en attente au plus | 4 | 0 |

Résumé k6 de la consultation : `catalogue-resume.json` ; rapport HTML : `catalogue-rapport.html`.

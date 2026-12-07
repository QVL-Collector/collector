const valeur = (donnees, metrique, cle) => {
  const m = donnees.metrics[metrique];
  return m && m.values && m.values[cle] !== undefined ? Math.round(m.values[cle] * 1000) / 1000 : null;
};

const seuils = (donnees) =>
  Object.entries(donnees.metrics)
    .filter(([, m]) => m.thresholds)
    .flatMap(([nom, m]) => Object.entries(m.thresholds).map(([regle, r]) => ({ metrique: nom, regle, respecte: r.ok })));

export function resume(donnees, scenario) {
  const duree = `http_req_duration{scenario:${scenario}}`;
  const echecs = `http_req_failed{scenario:${scenario}}`;
  const controles = `checks{scenario:${scenario}}`;
  const ligne = {
    scenario,
    requetes: valeur(donnees, 'http_reqs', 'count'),
    debit_moyen: valeur(donnees, 'http_reqs', 'rate'),
    p95_ms: valeur(donnees, duree, 'p(95)') ?? valeur(donnees, 'http_req_duration', 'p(95)'),
    p90_ms: valeur(donnees, duree, 'p(90)') ?? valeur(donnees, 'http_req_duration', 'p(90)'),
    mediane_ms: valeur(donnees, duree, 'med') ?? valeur(donnees, 'http_req_duration', 'med'),
    taux_erreur: valeur(donnees, echecs, 'rate') ?? valeur(donnees, 'http_req_failed', 'rate'),
    controles_reussis: valeur(donnees, controles, 'rate') ?? valeur(donnees, 'checks', 'rate'),
    seuils: seuils(donnees),
  };
  const texte = [
    `scenario ${scenario} : ${ligne.requetes} requetes, ${Number(ligne.debit_moyen).toFixed(1)} req/s`,
    `p95 ${Number(ligne.p95_ms).toFixed(0)} ms, mediane ${Number(ligne.mediane_ms).toFixed(0)} ms`,
    `erreurs ${(100 * Number(ligne.taux_erreur)).toFixed(2)} %, controles ${(100 * Number(ligne.controles_reussis)).toFixed(2)} %`,
    ...ligne.seuils.map((s) => `seuil ${s.metrique} ${s.regle} : ${s.respecte ? 'respecte' : 'DEPASSE'}`),
  ].join('\n');
  return { stdout: `${texte}\n<<<RESUME\n${JSON.stringify(ligne)}\nRESUME>>>\n` };
}

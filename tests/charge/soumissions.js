import http from 'k6/http';
import exec from 'k6/execution';
import { check } from 'k6';
import { SharedArray } from 'k6/data';
import { resume } from './resume.js';

const base = (__ENV.BASE || 'https://collector.qvl-project.com').replace(/\/$/, '');
const vendeurs = new SharedArray('vendeurs', () => JSON.parse(open(__ENV.JETONS)));
const amorcage = Boolean(__ENV.AMORCAGE);
const scenario = amorcage ? 'amorcage' : 'vague';
const photo = amorcage ? open(__ENV.PHOTO || './photo.jpg', 'b') : null;

const scenarios = amorcage
  ? {
      amorcage: {
        executor: 'shared-iterations',
        vus: vendeurs.length,
        iterations: Number(__ENV.NOMBRE || 100),
        maxDuration: '5m',
      },
    }
  : {
      vague: {
        executor: 'constant-arrival-rate',
        rate: Number(__ENV.DEBIT_VAGUE || 10),
        timeUnit: '1s',
        duration: __ENV.DUREE_VAGUE || '2m',
        preAllocatedVUs: vendeurs.length,
        maxVUs: vendeurs.length,
      },
    };

export const options = {
  scenarios,
  thresholds: {
    [`http_req_failed{scenario:${scenario}}`]: ['rate<0.01'],
    [`checks{scenario:${scenario}}`]: ['rate>=0.99'],
  },
};

const categoriesPetitPrix = ['bandes-dessinees', 'cartes-a-collectionner', 'figurines', 'vinyles'];

const entetes = (jeton, nom) => ({
  timeout: '10s',
  tags: { name: nom },
  headers: { Authorization: `Bearer ${jeton}`, 'Content-Type': 'application/json' },
});

export default function () {
  const vendeur = vendeurs[(exec.vu.idInTest - 1) % vendeurs.length];
  const categorie = categoriesPetitPrix[exec.scenario.iterationInTest % categoriesPetitPrix.length];
  const brouillon = http.post(
    `${base}/marche/v1/vendeur/articles`,
    JSON.stringify({
      titre: `Lot de collection ${exec.scenario.iterationInTest}`,
      description: 'Article de test de charge, etat correct, envoi soigne.',
      categorieId: categorie,
      prix: { montantCentimes: 1000 + (exec.scenario.iterationInTest % 50) * 100, devise: 'EUR' },
      fraisDePort: { montantCentimes: 500, devise: 'EUR' },
    }),
    entetes(vendeur.jeton, 'brouillon'),
  );
  if (!check(brouillon, { 'brouillon 201': (r) => r.status === 201 })) {
    return;
  }
  const article = `${base}/marche/v1/vendeur/articles/${brouillon.json('id')}`;
  let revision = brouillon.json('revision');
  if (photo) {
    const depot = http.post(`${article}/photos`, photo, {
      timeout: '10s',
      tags: { name: 'photo' },
      headers: { Authorization: `Bearer ${vendeur.jeton}`, 'Content-Type': 'image/jpeg' },
    });
    if (!check(depot, { 'photo 201': (r) => r.status === 201 })) {
      return;
    }
    revision = http.get(article, entetes(vendeur.jeton, 'relecture')).json('revision') ?? revision;
  }
  const soumission = http.post(
    `${article}/soumission`,
    JSON.stringify({ revision }),
    entetes(vendeur.jeton, 'soumission'),
  );
  check(soumission, { 'soumission 202': (r) => r.status === 202 });
}

export function handleSummary(donnees) {
  return resume(donnees, scenario);
}

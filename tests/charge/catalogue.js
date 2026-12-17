import http from 'k6/http';
import { check, sleep } from 'k6';
import { resume } from './resume.js';

const base = (__ENV.BASE || 'https://collector.qvl-project.com').replace(/\/$/, '');
const nominal = Number(__ENV.DEBIT_NOMINAL || 10);
const pic = Number(__ENV.DEBIT_PIC || 30);

export const options = {
  discardResponseBodies: false,
  scenarios: {
    consultation: {
      executor: 'ramping-arrival-rate',
      startRate: 1,
      timeUnit: '1s',
      preAllocatedVUs: Number(__ENV.VU_PREALLOUES || 50),
      maxVUs: Number(__ENV.VU_MAX || 300),
      stages: [
        { target: nominal, duration: '20s' },
        { target: nominal, duration: __ENV.NOMINAL || '1m' },
        { target: pic, duration: __ENV.MONTEE || '1m' },
        { target: pic, duration: __ENV.PIC || '3m' },
        { target: nominal, duration: __ENV.DESCENTE || '30s' },
        { target: nominal, duration: __ENV.FIN || '30s' },
      ],
    },
  },
  thresholds: {
    'http_req_duration{scenario:consultation}': ['p(95)<500'],
    'http_req_failed{scenario:consultation}': ['rate<0.01'],
    'checks{scenario:consultation}': ['rate>=0.99'],
  },
};

const parametres = (nom) => ({ timeout: '10s', tags: { name: nom } });

export function setup() {
  let categories;
  let page;
  for (let essai = 1; essai <= 5; essai += 1) {
    categories = http.get(`${base}/marche/v1/categories`, parametres('categories'));
    page = http.get(`${base}/marche/v1/articles`, parametres('catalogue'));
    if (categories.status === 200 && page.status === 200) {
      break;
    }
    sleep(3);
  }
  if (categories.status !== 200 || page.status !== 200) {
    throw new Error(`catalogue injoignable : categories ${categories.status}, articles ${page.status}`);
  }
  const elements = page.json('elements') || [];
  if (elements.length === 0) {
    throw new Error('catalogue vide : lancer l amorcage avant le tir');
  }
  return {
    categories: (categories.json('elements') || []).map((c) => c.id),
    articles: elements.map((a) => a.id),
  };
}

const auHasard = (liste) => liste[Math.floor(Math.random() * liste.length)];

export default function (donnees) {
  const tirage = Math.random();
  if (tirage < 0.6) {
    const r = http.get(`${base}/marche/v1/articles`, parametres('catalogue'));
    check(r, {
      'catalogue 200': (x) => x.status === 200,
      'catalogue non vide': (x) => x.status === 200 && (x.json('elements') || []).length > 0,
    });
  } else if (tirage < 0.85 && donnees.categories.length > 0) {
    const r = http.get(`${base}/marche/v1/articles?categorie=${auHasard(donnees.categories)}`, parametres('catalogue-categorie'));
    check(r, {
      'categorie 200': (x) => x.status === 200,
      'categorie lisible': (x) => x.status === 200 && Array.isArray(x.json('elements')),
    });
  } else {
    const id = auHasard(donnees.articles);
    const r = http.get(`${base}/marche/v1/articles/${id}`, parametres('article'));
    check(r, {
      'article 200': (x) => x.status === 200,
      'article attendu': (x) => x.status === 200 && x.json('id') === id,
    });
  }
}

export function handleSummary(donnees) {
  return resume(donnees, 'consultation');
}

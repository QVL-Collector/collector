import { test as base, expect, type APIResponse, type Page } from '@playwright/test';
import { Collector } from '../../e2e/support/collector';
import type { Langue } from '../../e2e/support/langues';

export type ViolationCsp = {
  readonly document: string;
  readonly directive: string;
  readonly bloque: string;
};

export type ArticlePublie = {
  readonly id: string;
  readonly titre: string;
  readonly prixCentimes: number;
  readonly categorie: { readonly id: string; readonly libelle: string };
};

export type FicheArticle = ArticlePublie & {
  readonly description: string;
  readonly fraisDePortCentimes: number | null;
};

export type ArticleAvecPhoto = {
  readonly article: ArticlePublie;
  readonly photos: readonly string[];
};

export type ConfigurationSite = {
  readonly autorite: URL;
  readonly clientId: string;
};

export const identifiantInconnu = '00000000-0000-4000-8000-000000000000';

const tailleMaximale = 50;
const signalementCsp = 'collectorSignalerViolationCsp';

type Objet = Readonly<Record<string, unknown>>;

function objet(valeur: unknown, chemin: string): Objet {
  if (typeof valeur !== 'object' || valeur === null || Array.isArray(valeur)) {
    throw new Error(`${chemin} : objet JSON attendu`);
  }
  return valeur as Objet;
}

function tableau(valeur: unknown, chemin: string): readonly unknown[] {
  if (!Array.isArray(valeur)) {
    throw new Error(`${chemin} : tableau JSON attendu`);
  }
  return valeur;
}

function chaine(valeur: unknown, chemin: string): string {
  if (typeof valeur !== 'string' || valeur === '') {
    throw new Error(`${chemin} : chaîne non vide attendue`);
  }
  return valeur;
}

function centimes(valeur: unknown, chemin: string): number {
  const montant = objet(valeur, chemin).montantCentimes;
  if (typeof montant !== 'number' || !Number.isInteger(montant)) {
    throw new Error(`${chemin}.montantCentimes : entier attendu`);
  }
  return montant;
}

function articlePublie(valeur: unknown, chemin: string): ArticlePublie {
  const article = objet(valeur, chemin);
  const categorie = objet(article.categorie, `${chemin}.categorie`);
  return {
    id: chaine(article.id, `${chemin}.id`),
    titre: chaine(article.titre, `${chemin}.titre`),
    prixCentimes: centimes(article.prix, `${chemin}.prix`),
    categorie: {
      id: chaine(categorie.id, `${chemin}.categorie.id`),
      libelle: chaine(categorie.libelle, `${chemin}.categorie.libelle`),
    },
  };
}

async function corpsJson(reponse: APIResponse, description: string): Promise<unknown> {
  expect(reponse.status(), `${description} : statut HTTP`).toBe(200);
  return reponse.json();
}

export function directivesCsp(entete: string): ReadonlyMap<string, readonly string[]> {
  return new Map(
    entete
      .split(';')
      .map((directive) => directive.trim().split(/\s+/))
      .filter(([nom]) => nom !== undefined && nom !== '')
      .map(([nom = '', ...sources]) => [nom.toLowerCase(), sources]),
  );
}

export class SiteDeploye {
  readonly violationsCsp: ViolationCsp[] = [];
  readonly origine: string;

  constructor(
    readonly page: Page,
    adresse: string,
  ) {
    this.origine = new URL(adresse).origin;
  }

  collector(langue: Langue = 'fr'): Collector {
    return new Collector(this.page, langue);
  }

  async surveillerCsp(): Promise<void> {
    await this.page.exposeFunction(signalementCsp, (violation: ViolationCsp) => {
      this.violationsCsp.push(violation);
    });
    await this.page.addInitScript((nom) => {
      document.addEventListener('securitypolicyviolation', (evenement) => {
        const signaler: unknown = Reflect.get(window, nom);
        if (typeof signaler === 'function') {
          Reflect.apply(signaler, window, [
            {
              document: evenement.documentURI,
              directive: evenement.effectiveDirective,
              bloque: evenement.blockedURI,
            },
          ]);
        }
      });
    }, signalementCsp);
    this.page.on('console', (message) => {
      const texte = message.text();
      if (/Content Security Policy/i.test(texte) && this.estSurLeSite(this.page.url())) {
        this.violationsCsp.push({ document: this.page.url(), directive: 'console', bloque: texte });
      }
    });
  }

  estSurLeSite(adresse: string): boolean {
    try {
      return new URL(adresse).origin === this.origine;
    } catch {
      return false;
    }
  }

  violationsDuSite(): readonly ViolationCsp[] {
    return this.violationsCsp.filter((violation) => this.estSurLeSite(violation.document));
  }

  async configuration(): Promise<ConfigurationSite> {
    const corps = objet(
      await corpsJson(await this.page.request.get('/config.json'), 'config.json'),
      'config.json',
    );
    const oidc = objet(corps.oidc, 'config.json.oidc');
    return {
      autorite: new URL(chaine(oidc.authority, 'oidc.authority')),
      clientId: chaine(oidc.clientId, 'oidc.clientId'),
    };
  }

  async articlesPublies(categorie?: string): Promise<readonly ArticlePublie[]> {
    const parametres = new URLSearchParams({ page: '1', taille: String(tailleMaximale) });
    if (categorie !== undefined) {
      parametres.set('categorie', categorie);
    }
    const corps = objet(
      await corpsJson(
        await this.page.request.get(`/marche/v1/articles?${parametres.toString()}`),
        'liste publique des articles',
      ),
      'articles',
    );
    return tableau(corps.elements, 'elements').map((element, rang) =>
      articlePublie(element, `elements[${String(rang)}]`),
    );
  }

  async premierArticlePublie(): Promise<ArticlePublie> {
    const [premier] = await this.articlesPublies();
    if (premier === undefined) {
      throw new Error('catalogue vide : amorcer le jeu de démonstration avant de rejouer');
    }
    return premier;
  }

  async fiche(id: string): Promise<FicheArticle> {
    const corps = await corpsJson(
      await this.page.request.get(`/marche/v1/articles/${encodeURIComponent(id)}`),
      `fiche publique ${id}`,
    );
    const fiche = objet(corps, 'fiche');
    return {
      ...articlePublie(corps, 'fiche'),
      description: typeof fiche.description === 'string' ? fiche.description : '',
      fraisDePortCentimes:
        fiche.fraisDePort === null || fiche.fraisDePort === undefined
          ? null
          : centimes(fiche.fraisDePort, 'fiche.fraisDePort'),
    };
  }

  async statutFiche(id: string): Promise<number> {
    return (await this.page.request.get(`/marche/v1/articles/${encodeURIComponent(id)}`)).status();
  }

  async photos(id: string): Promise<readonly string[]> {
    const corps = objet(
      await corpsJson(
        await this.page.request.get(`/marche/v1/articles/${encodeURIComponent(id)}/photos`),
        `photos de ${id}`,
      ),
      'photos',
    );
    return tableau(corps.elements, 'elements').map((element, rang) =>
      chaine(objet(element, `elements[${String(rang)}]`).url, `elements[${String(rang)}].url`),
    );
  }

  async articleAvecPhoto(impose: string | undefined): Promise<ArticleAvecPhoto | null> {
    const candidats =
      impose === undefined || impose.trim() === ''
        ? await this.articlesPublies()
        : [await this.fiche(impose.trim())];
    for (const article of candidats) {
      const photos = await this.photos(article.id);
      if (photos.length > 0) {
        return { article, photos };
      }
    }
    return null;
  }

  async enTetes(chemin: string): Promise<Readonly<Record<string, string>>> {
    const reponse = await this.page.request.get(chemin, { maxRedirects: 0 });
    expect(reponse.status(), `${chemin} : statut HTTP`).toBe(200);
    return reponse.headers();
  }
}

export const test = base.extend<{ readonly site: SiteDeploye }>({
  site: async ({ page, baseURL }, fournir) => {
    if (baseURL === undefined) {
      throw new Error(
        'baseURL absente : lancer avec playwright.deploye.config.ts et COLLECTOR_URL',
      );
    }
    const site = new SiteDeploye(page, baseURL);
    await site.surveillerCsp();
    await fournir(site);
    expect(site.violationsDuSite(), 'aucune violation de la CSP sur les pages du site').toEqual([]);
  },
});

export { expect };

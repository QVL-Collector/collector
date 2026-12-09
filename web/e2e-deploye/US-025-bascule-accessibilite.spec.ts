import { violationsBloquantes } from '../e2e/support/accessibilite';
import type { Collector } from '../e2e/support/collector';
import type { Langue } from '../e2e/support/langues';
import { textes } from '../e2e/support/textes';
import { expect, identifiantInconnu, test, type SiteDeploye } from './support/siteDeploye';

const { fr, en } = textes;

type EcranPublic = {
  readonly nom: string;
  readonly ouvrir: (site: SiteDeploye, collector: Collector) => Promise<void>;
};

const ecransPublics: readonly EcranPublic[] = [
  {
    nom: 'catalogue',
    ouvrir: async (_site, collector) => {
      await collector.ouvrir('/');
      await expect(collector.page.getByRole('article').first()).toBeVisible();
    },
  },
  {
    nom: 'fiche article',
    ouvrir: async (site, collector) => {
      const premier = await site.premierArticlePublie();
      await collector.ouvrir(`/articles/${premier.id}`);
      await expect(collector.page.getByText(collector.textes.vendeurParticulier)).toBeVisible();
    },
  },
  {
    nom: 'fiche introuvable',
    ouvrir: async (_site, collector) => {
      await collector.ouvrir(`/articles/${identifiantInconnu}`);
      await expect(collector.titrePrincipal()).toHaveText(collector.textes.articleIntrouvable);
    },
  },
  {
    nom: 'page introuvable',
    ouvrir: async (_site, collector) => {
      await collector.ouvrir('/page-inexistante');
      await expect(collector.titrePrincipal()).toHaveText(collector.textes.pageIntrouvable);
    },
  },
];

const langues: readonly Langue[] = ['fr', 'en'];

test.describe('US-025-AC1 bascule français et anglais sans rechargement, site déployé', () => {
  test('Given le catalogue en français, When le visiteur choisit l’anglais puis ouvre une fiche, Then les textes passent en anglais sans rechargement et le choix est conservé', async ({
    site,
  }) => {
    const { page } = site;
    const premier = await site.premierArticlePublie();
    const collector = site.collector();
    await collector.ouvrir('/');
    await expect(page.getByRole('button', { name: fr.seConnecter })).toBeVisible();
    await expect(page.locator('html')).toHaveAttribute('lang', 'fr');
    await collector.poserMarqueurSansRechargement();

    await collector.choisirLangue('en');

    await expect(page.getByRole('button', { name: en.seConnecter })).toBeVisible();
    await expect(page.getByRole('button', { name: fr.seConnecter })).toHaveCount(0);
    await page.getByRole('heading', { level: 2, name: premier.titre, exact: true }).first().click();
    await page.waitForURL((url) => url.pathname === `/articles/${premier.id}`);
    await expect(page.getByRole('main').getByText(en.vendeurParticulier)).toBeVisible();
    await expect(page.locator('html')).toHaveAttribute('lang', 'en');
    await page.getByRole('link', { name: en.retourCatalogue }).click();
    await expect(page.getByRole('button', { name: en.seConnecter })).toBeVisible();
    expect(await collector.marqueurSansRechargementPresent()).toBe(true);

    await collector.choisirLangue('fr');

    await expect(page.getByRole('button', { name: fr.seConnecter })).toBeVisible();
    expect(await collector.marqueurSansRechargementPresent()).toBe(true);
  });
});

test.describe('US-025-AC4 axe-core WCAG 2.1 A et AA sur les écrans publics, site déployé', () => {
  for (const langue of langues) {
    for (const ecran of ecransPublics) {
      test(`${ecran.nom} (${langue}) : aucune violation serious ou critical`, async ({ site }) => {
        const collector = site.collector(langue);
        await collector.navigateurEn(langue);
        await ecran.ouvrir(site, collector);
        await expect(site.page.locator('html')).toHaveAttribute('lang', langue);
        expect(await violationsBloquantes(site.page)).toEqual([]);
      });
    }
  }
});

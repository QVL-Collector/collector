import { violationsBloquantes } from '../e2e/support/accessibilite';
import { contenant } from '../e2e/support/collector';
import { enEuros } from '../e2e/support/reservation';
import { textes } from '../e2e/support/textes';
import { expect, identifiantInconnu, test } from './support/siteDeploye';

const { fr } = textes;

test.describe('US-010 catalogue public, site déployé', () => {
  test('AC1 AC6 Given des articles publiés, When un visiteur non connecté ouvre le catalogue, Then il voit titre, prix et catégorie, et axe-core ne relève aucune violation sérieuse', async ({
    site,
  }) => {
    const { page } = site;
    const premier = await site.premierArticlePublie();
    const collector = site.collector();

    await collector.ouvrir('/');

    await expect(collector.titrePrincipal()).toHaveText(fr.catalogue);
    await expect(page.getByRole('button', { name: fr.seConnecter })).toBeVisible();
    const carte = page
      .getByRole('article')
      .filter({ hasText: contenant(premier.titre) })
      .first();
    await expect(carte.getByRole('heading', { level: 2 })).toHaveText(premier.titre);
    await expect(carte).toContainText(enEuros(premier.prixCentimes, 'fr'));
    await expect(carte).toContainText(premier.categorie.libelle);
    expect(await violationsBloquantes(page)).toEqual([]);
  });

  test('AC2 Given un identifiant d’article non publié, When l’API publique est interrogée, Then elle répond 404', async ({
    site,
  }) => {
    expect(await site.statutFiche(identifiantInconnu)).toBe(404);
  });
});

test.describe('US-023 filtre et fiche, site déployé', () => {
  test('AC1 Given une catégorie, When le visiteur la choisit, Then seuls les articles publiés de cette catégorie sont listés', async ({
    site,
  }) => {
    const { page } = site;
    const { categorie } = await site.premierArticlePublie();
    const attendus = await site.articlesPublies(categorie.id);
    expect(attendus.every((article) => article.categorie.id === categorie.id)).toBe(true);
    const collector = site.collector();

    await collector.ouvrir(`/?categorie=${encodeURIComponent(categorie.id)}`);

    const cartes = page.getByRole('article');
    await expect(cartes.first()).toBeVisible();
    for (const carte of await cartes.all()) {
      await expect(carte).toContainText(categorie.libelle);
    }
    expect(await violationsBloquantes(page)).toEqual([]);
  });

  test('AC2 AC5 Given un article publié, When le visiteur ouvre sa fiche depuis le catalogue, Then il voit titre, prix, frais de port, catégorie et « vendeur particulier », sans violation axe sérieuse', async ({
    site,
  }) => {
    const { page } = site;
    const premier = await site.premierArticlePublie();
    const fiche = await site.fiche(premier.id);
    const collector = site.collector();
    await collector.ouvrir('/');

    await page.getByRole('heading', { level: 2, name: premier.titre, exact: true }).first().click();

    await page.waitForURL((url) => url.pathname === `/articles/${premier.id}`);
    await expect(collector.titrePrincipal()).toHaveText(fiche.titre);
    const principal = page.getByRole('main');
    await expect(principal.getByText(fr.vendeurParticulier)).toBeVisible();
    await expect(principal).toContainText(enEuros(fiche.prixCentimes, 'fr'));
    await expect(principal).toContainText(fiche.categorie.libelle);
    if (fiche.fraisDePortCentimes !== null) {
      await expect(principal).toContainText(enEuros(fiche.fraisDePortCentimes, 'fr'));
    }
    expect(await violationsBloquantes(page)).toEqual([]);
  });

  test('AC3 Given l’adresse d’un article non publié, When un visiteur l’ouvre, Then il voit « article introuvable »', async ({
    site,
  }) => {
    const collector = site.collector();

    await collector.ouvrir(`/articles/${identifiantInconnu}`);

    await expect(collector.titrePrincipal()).toHaveText(fr.articleIntrouvable);
    expect(await violationsBloquantes(site.page)).toEqual([]);
  });
});

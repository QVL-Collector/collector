import { imageChargee, photoDeLArticle, textesPhotos } from '../e2e/US-020/photos';
import { directivesCsp, expect, test } from './support/siteDeploye';

const sourcesInternes = new Set(["'self'", 'blob:']);

function origineAttendue(valeur: string | undefined): string | null {
  const saisie = (valeur ?? '').trim();
  return saisie === '' ? null : new URL(saisie).origin;
}

test.describe('US-020-AC8 photo servie par l’origine autorisée par la CSP, site déployé', () => {
  test('Given un article publié avec photo, When un visiteur ouvre sa fiche, Then la photo vient du bucket, img-src n’autorise que ce bucket et aucune violation CSP n’est relevée', async ({
    site,
  }) => {
    const { page } = site;
    const cible = await site.articleAvecPhoto(process.env.COLLECTOR_ARTICLE_PHOTO);
    expect(
      cible,
      'aucun article publié avec photo : déposer une photo (US-020) puis rejouer, ou poser COLLECTOR_ARTICLE_PHOTO',
    ).not.toBeNull();
    if (cible === null) {
      return;
    }
    const origineDesPhotos = new Set(cible.photos.map((url) => new URL(url).origin));
    expect(origineDesPhotos.size, 'une seule origine pour les photos').toBe(1);
    const [originePhoto = ''] = origineDesPhotos;
    expect(new URL(originePhoto).protocol).toBe(new URL(site.origine).protocol);
    const imposee = origineAttendue(process.env.COLLECTOR_PHOTOS_ORIGIN);
    if (imposee !== null) {
      expect(originePhoto).toBe(imposee);
    }

    const reponse = await page.goto(`/articles/${cible.article.id}`);

    const csp = (await reponse?.allHeaders())?.['content-security-policy'] ?? '';
    const imgSrc = directivesCsp(csp).get('img-src') ?? [];
    expect(imgSrc).toContain(originePhoto);
    expect(imgSrc.filter((source) => !sourcesInternes.has(source))).toEqual([originePhoto]);
    await expect(page.getByRole('region', { name: textesPhotos.fr.photosDeLaFiche })).toBeVisible();
    const photo = photoDeLArticle(page, cible.article.titre).first();
    await expect(photo).toBeVisible();
    await expect.poll(() => imageChargee(photo)).toBe(true);
    const source = (await photo.getAttribute('src')) ?? '';
    expect(new URL(source).origin).toBe(originePhoto);
    expect(new URL(source).searchParams.has('X-Amz-Signature'), 'URL présignée').toBe(true);
    await expect.poll(() => site.violationsDuSite()).toEqual([]);
  });
});

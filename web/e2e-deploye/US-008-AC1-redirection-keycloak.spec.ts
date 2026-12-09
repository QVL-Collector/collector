import { textes } from '../e2e/support/textes';
import { expect, test } from './support/siteDeploye';

const { fr } = textes;
const pointAutorisation = '/protocol/openid-connect/auth';

test.describe('US-008 redirection vers Keycloak, sans saisie d’identifiants, site déployé', () => {
  test('AC1 AC5 Given un visiteur sur le site, When il clique « Se connecter », Then il arrive sur la page de connexion du realm collector par un flux code avec PKCE S256', async ({
    site,
  }) => {
    const { page } = site;
    const { autorite, clientId } = await site.configuration();
    expect(autorite.protocol).toBe('https:');
    expect(autorite.hostname).toBe(`auth.${new URL(site.origine).hostname}`);
    expect(autorite.pathname).toBe('/realms/collector');
    const collector = site.collector();
    await collector.ouvrir('/');
    const demande = page.waitForRequest(
      (requete) =>
        requete.url().startsWith(`${autorite.href}${pointAutorisation}`) &&
        requete.isNavigationRequest(),
    );

    await page.getByRole('button', { name: fr.seConnecter }).click();

    const parametres = new URL((await demande).url()).searchParams;
    expect(parametres.get('client_id')).toBe(clientId);
    expect(parametres.get('response_type')).toBe('code');
    expect(parametres.get('code_challenge_method')).toBe('S256');
    expect(parametres.get('code_challenge') ?? '').not.toBe('');
    expect(parametres.get('redirect_uri')).toBe(`${site.origine}/rappel`);
    expect(parametres.get('scope')?.split(' ')).toContain('openid');
    await page.waitForURL((url) => url.origin === autorite.origin);
    await expect(page.locator('input[type="password"]')).toBeVisible();
    await expect(page.locator('input[name="username"]')).toBeVisible();
  });

  test('AC7 Given le fournisseur d’identité exposé, When la découverte et les consoles sont demandées, Then la découverte répond 200 et les consoles 404', async ({
    site,
  }) => {
    const { autorite } = await site.configuration();
    const requete = site.page.request;
    const decouverte = await requete.get(`${autorite.href}/.well-known/openid-configuration`);
    expect(decouverte.status()).toBe(200);
    for (const chemin of ['/admin/', '/realms/master/', '/realms/collector/account']) {
      const reponse = await requete.get(`${autorite.origin}${chemin}`, { maxRedirects: 0 });
      expect(reponse.status(), chemin).toBe(404);
    }
  });
});

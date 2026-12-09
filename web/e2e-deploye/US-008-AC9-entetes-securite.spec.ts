import { directivesCsp, expect, test } from './support/siteDeploye';

const enTetesFixes: Readonly<Record<string, string>> = {
  'x-content-type-options': 'nosniff',
  'referrer-policy': 'no-referrer',
  'x-frame-options': 'DENY',
  'cross-origin-opener-policy': 'same-origin',
  'cross-origin-resource-policy': 'same-origin',
};

const directivesFermees: Readonly<Record<string, readonly string[]>> = {
  'default-src': ["'self'"],
  'script-src': ["'self'"],
  'font-src': ["'self'"],
  'frame-ancestors': ["'none'"],
  'base-uri': ["'none'"],
  'form-action': ["'self'"],
  'object-src': ["'none'"],
};

const hsts = 'max-age=31536000; includeSubDomains';

const pagesServies = ['/', '/articles/inconnu', '/config.json'];

test.describe('US-008-AC9 en-têtes de sécurité du front, site déployé', () => {
  for (const chemin of pagesServies) {
    test(`Given ${chemin} servi par nginx derrière l’ALB, When ses en-têtes sont relus, Then la CSP est stricte et les en-têtes de sécurité sont présents`, async ({
      site,
    }) => {
      const { autorite } = await site.configuration();
      const entetes = await site.enTetes(chemin);

      for (const [nom, valeur] of Object.entries(enTetesFixes)) {
        expect(entetes[nom], nom).toBe(valeur);
      }
      expect(entetes['permissions-policy']).toContain('camera=()');
      expect(entetes['permissions-policy']).toContain('geolocation=()');
      if (new URL(site.origine).protocol === 'https:') {
        expect(entetes['strict-transport-security']).toBe(hsts);
      }
      const directives = directivesCsp(entetes['content-security-policy'] ?? '');
      for (const [nom, sources] of Object.entries(directivesFermees)) {
        expect(directives.get(nom), nom).toEqual(sources);
      }
      expect(directives.get('connect-src')).toEqual(["'self'", autorite.origin]);
      expect(directives.get('style-src')).toEqual(["'self'", "'unsafe-inline'"]);
    });
  }

  test('Given config.json et l’entrée de l’application, When leurs en-têtes de cache sont relus, Then la configuration n’est jamais mise en cache', async ({
    site,
  }) => {
    expect((await site.enTetes('/config.json'))['cache-control']).toBe('no-store');
    expect((await site.enTetes('/'))['cache-control']).toBe('no-cache');
  });
});

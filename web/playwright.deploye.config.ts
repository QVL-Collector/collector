import { defineConfig, devices } from '@playwright/test';

const exempleAdresse = 'https://collector.qvl-project.com';

function adresseDuSite(valeur: string | undefined): string {
  const saisie = (valeur ?? '').trim();
  if (saisie === '') {
    throw new Error(
      `COLLECTOR_URL absente : adresse du site déployé attendue (ex. ${exempleAdresse})`,
    );
  }
  const adresse = new URL(saisie);
  if (adresse.protocol !== 'https:' && adresse.protocol !== 'http:') {
    throw new Error(`COLLECTOR_URL : protocole http ou https attendu, reçu ${adresse.protocol}`);
  }
  return adresse.origin;
}

function dossierDuRapport(valeur: string | undefined): string {
  const saisie = (valeur ?? '').trim();
  return saisie === '' ? 'playwright-report/deploye' : saisie;
}

export default defineConfig({
  testDir: './e2e-deploye',
  outputDir: './test-results/deploye',
  fullyParallel: true,
  forbidOnly: true,
  retries: 0,
  workers: 2,
  timeout: 60_000,
  expect: { timeout: 15_000 },
  reporter: [
    ['list'],
    ['html', { open: 'never', outputFolder: dossierDuRapport(process.env.COLLECTOR_RAPPORT) }],
  ],
  use: {
    ...devices['Desktop Chrome'],
    baseURL: adresseDuSite(process.env.COLLECTOR_URL),
    locale: 'fr-FR',
    timezoneId: 'Europe/Paris',
    trace: 'retain-on-failure',
    screenshot: 'on',
  },
  projects: [{ name: 'site-deploye' }],
});

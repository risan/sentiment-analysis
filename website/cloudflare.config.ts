import { defineConfig } from 'cf/config';

// Static files only, without a Worker script. Workers Builds deploys main with `npm run cf:deploy`.
export default defineConfig({
  worker: {
    name: 'sentiment-analysis',
    compatibilityDate: '2026-09-30',
    domains: ['sentiment-analysis.risanb.com'],
    workersDev: false,
    assets: { notFoundHandling: '404-page' },
  },
});

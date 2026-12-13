import { defineConfig } from 'cf/config';

export default defineConfig({
  worker: {
    name: 'blendthink-blog',
    compatibilityDate: '2026-12-13',
    domains: ['blog.blendthink.dev'],
    workersDev: false,
    previewUrls: false,
  },
});

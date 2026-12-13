import { fileURLToPath } from 'node:url';
import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import salesforce from '@salesforce/vite-plugin-ui-bundle';

const page = (name: string): string => fileURLToPath(new URL(name, import.meta.url));

// Two HTML entries so each page type can carry its own link preview tags
// (index.html for the home page, opportunity.html for /opportunity/*).
export default defineConfig({
  base: './',
  plugins: [react(), salesforce()],
  build: {
    outDir: 'dist',
    assetsDir: 'assets',
    sourcemap: false,
    rollupOptions: {
      input: {
        index: page('./index.html'),
        opportunity: page('./opportunity.html'),
      },
    },
  },
});

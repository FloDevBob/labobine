import { defineConfig } from 'vite'

// Sur GitHub Pages, le site est servi sous /<dépôt>/ : la base vient de VITE_BASE (workflow), « / » en local.
export default defineConfig({
  base: process.env.VITE_BASE ?? '/',
  server: { port: 5173 },
  build: { target: 'es2022' },
})

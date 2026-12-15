import { defineConfig } from 'vite';
import { sites } from '@openai/sites-vite-plugin';
import { fileURLToPath } from 'node:url';

const page = name => fileURLToPath(new URL(name, import.meta.url));

export default defineConfig({
  plugins: [sites()],
  build: {
    target: 'es2022',
    rollupOptions: {
      input: {
        app: page('index.html'),
        central: page('bloco-3-central.html'),
        clube: page('bloco-2-clube.html'),
        estudio: page('bloco-2-estudio.html'),
        album: page('bloco-4-album.html'),
        ranking: page('bloco-5-ranking.html'),
        elenco: page('bloco-6-elenco.html'),
        partida: page('bloco-7-partida.html'),
        taticas: page('bloco-8-taticas.html'),
        evolucao: page('bloco-10-evolucao.html'),
        estadio: page('bloco-11-estadio.html'),
        social: page('bloco-12-social.html')
      }
    }
  }
});


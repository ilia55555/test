// Bundles web/ into frontend-dist/ (fully offline: no CDN).
import { build } from 'esbuild';
import { cpSync, rmSync, mkdirSync } from 'node:fs';
rmSync('frontend-dist', { recursive: true, force: true });
mkdirSync('frontend-dist/vendor', { recursive: true });
await build({ entryPoints: ['web/app.js'], bundle: true, format: 'esm', target: 'es2022', minify: true, outfile: 'frontend-dist/app.js', legalComments: 'external' });
for (const f of ['index.html', 'style.css']) cpSync(`web/${f}`, `frontend-dist/${f}`);
cpSync('vendor', 'frontend-dist/vendor', { recursive: true });
console.log('frontend-dist ready');

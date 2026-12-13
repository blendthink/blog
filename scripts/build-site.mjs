import { spawn } from 'node:child_process';
import { cp, lstat, mkdir, mkdtemp, readFile, writeFile } from 'node:fs/promises';
import { basename, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const buildRoot = join(root, 'build');
const demoBuildRoot = join(buildRoot, 'article-demos');
const args = process.argv.slice(2);
if (args.some(arg => !['--offline', '--stage-only'].includes(arg))) {
  throw new Error('Usage: node scripts/build-site.mjs [--offline | --stage-only]');
}
const demos = [
  {source: 'infinite_canvas', slug: 'infinite-canvas'},
  {source: 'card_table', slug: 'card-table'},
  {source: 'document_editor', slug: 'document-editor'},
  {source: 'interactive_map', slug: 'interactive-map'},
];
const article = '/articles/flutter-widget-freeze/';
const bootstrap = '<script src="flutter_bootstrap.js" async></script>';

async function flutter(cwd, command) {
  await new Promise((resolve, reject) => {
    const child = spawn('flutter', command, {
      cwd,
      stdio: ['ignore', process.stderr, process.stderr],
    });
    child.once('error', reject);
    child.once('exit', code => {
      if (code === 0) resolve();
      else reject(new Error(`flutter ${command.join(' ')} failed in ${cwd} (exit ${code})`));
    });
  });
}

const builds = [];
await mkdir(demoBuildRoot, {recursive: true});
for (const {source, slug} of demos) {
  const project = join(root, 'demos', source);
  const href = `/demos/${slug}/`;
  const directory = join(demoBuildRoot, slug);
  if (!args.includes('--stage-only')) {
    await flutter(project, ['pub', 'get', '--enforce-lockfile', ...(args.includes('--offline') ? ['--offline'] : [])]);
    await flutter(project, [
      'build', 'web', '--release', '--no-pub', '--base-href', href,
      '--no-web-resources-cdn', '--pwa-strategy=none', '--output', directory,
    ]);
  }
  const html = await readFile(join(directory, 'index.html'), 'utf8');
  if (!html.includes(`<base href="${href}">`) || !html.includes(bootstrap)) {
    throw new Error(`Rebuild ${source} for ${href} before staging assets.`);
  }
  builds.push({slug, directory, html});
}

const output = await mkdtemp(join(buildRoot, 'blog-'));
await cp(join(root, 'site'), output, {recursive: true});
await cp(join(root, 'articles', 'flutter-widget-freeze'), join(output, article.slice(1)), {recursive: true});
for (const {slug, directory, html} of builds) {
  const target = join(output, 'demos', slug);
  await cp(directory, target, {
    recursive: true,
    filter: async source => {
      const name = basename(source);
      if (name.startsWith('.') || name.endsWith('.map') || name.endsWith('.symbols')) return false;
      if ((await lstat(source)).isSymbolicLink()) {
        throw new Error(`Unexpected symlink in the Flutter web build: ${source}`);
      }
      return true;
    },
  });
  await writeFile(
    join(target, 'index.html'),
    html.replace(bootstrap, `<script src="${article}frame-ready.js"></script>\n  ${bootstrap}`),
  );
}

console.log(output);

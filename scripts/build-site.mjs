import { spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { cp, lstat, mkdir, mkdtemp, readFile, rename, rm, writeFile } from 'node:fs/promises';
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
const bootstrap = '<script src="flutter_bootstrap.js" async></script>';
const fontUrl = 'https://raw.githubusercontent.com/google/fonts/97b86ff6f36da243cc5de16185f9e82eebec2970/ofl/notosansjp/NotoSansJP%5Bwght%5D.ttf';
const fontSha256 = 'c2f3b4d463500a2ddcd3849cded1fceeb9fd6d1c32e6cbecd568453ba50fc68f';

async function run(executable, cwd, command) {
  await new Promise((resolve, reject) => {
    const child = spawn(executable, command, {
      cwd,
      stdio: ['ignore', process.stderr, process.stderr],
    });
    child.once('error', reject);
    child.once('exit', code => {
      if (code === 0) resolve();
      else reject(new Error(`${executable} ${command.join(' ')} failed in ${cwd} (exit ${code})`));
    });
  });
}

async function prepareOgFont() {
  const fonts = join(buildRoot, 'fonts');
  const font = join(fonts, 'NotoSansJP.ttf');
  const cached = await readFile(font).catch(error => {
    if (error.code !== 'ENOENT') throw error;
    return null;
  });
  const matches = bytes => createHash('sha256').update(bytes).digest('hex') === fontSha256;
  if (cached && matches(cached)) return font;
  if (args.includes('--offline')) {
    throw new Error('OGP font is missing or invalid. Run once without --offline.');
  }
  const response = await fetch(fontUrl, {
    redirect: 'error',
    signal: AbortSignal.timeout(30_000),
  });
  if (!response.ok) throw new Error(`OGP font download failed (HTTP ${response.status}).`);
  const bytes = Buffer.from(await response.arrayBuffer());
  if (!matches(bytes)) throw new Error('OGP font checksum mismatch.');
  await mkdir(fonts, {recursive: true});
  const work = await mkdtemp(join(fonts, '.download-'));
  try {
    const temporaryFont = join(work, 'font.ttf');
    await writeFile(temporaryFont, bytes);
    await rename(temporaryFont, font);
  } finally {
    await rm(work, {recursive: true});
  }
  return font;
}

const ogFont = await prepareOgFont();
const builds = [];
await mkdir(demoBuildRoot, {recursive: true});
for (const {source, slug} of demos) {
  const project = join(root, 'demos', source);
  const href = `/demos/${slug}/`;
  const directory = join(demoBuildRoot, slug);
  if (!args.includes('--stage-only')) {
    await run('flutter', project, ['pub', 'get', '--enforce-lockfile', ...(args.includes('--offline') ? ['--offline'] : [])]);
    await run('flutter', project, [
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
await run('dart', root, ['run', 'tool/build_blog.dart', output, ogFont]);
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
    html.replace(bootstrap, `<script src="/frame-ready.js"></script>\n  ${bootstrap}`),
  );
}

console.log(output);

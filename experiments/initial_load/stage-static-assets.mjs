import { copyFile, cp, lstat, mkdir, mkdtemp, readFile } from 'node:fs/promises';
import { basename, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const experiment = fileURLToPath(new URL('.', import.meta.url));
const build = join(experiment, 'build');
const flutter = join(build, 'web');
const html = await readFile(join(flutter, 'index.html'), 'utf8');
if (!html.includes('<base href="/flutter/">')) {
  throw new Error('Build Flutter Web with --base-href /flutter/ before staging assets.');
}
const staging = await mkdtemp(join(build, 'cloudflare-assets-'));
await mkdir(join(staging, 'html'));
await copyFile(join(experiment, 'host', 'index.html'), join(staging, 'html', 'index.html'));
await copyFile(join(experiment, 'host', '_headers'), join(staging, '_headers'));
await cp(flutter, join(staging, 'flutter'), {
  recursive: true,
  filter: async (source) => {
    const name = basename(source);
    if (name.startsWith('.') || name.endsWith('.map') || name.endsWith('.symbols')) return false;
    if ((await lstat(source)).isSymbolicLink()) {
      throw new Error(`Unexpected symlink in the Flutter web build: ${source}`);
    }
    return true;
  },
});
console.log(staging);

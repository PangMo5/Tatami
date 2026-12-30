// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only
import {mkdirSync, readdirSync, statSync, writeFileSync} from 'node:fs';
import {join, sep} from 'node:path';

// Deployments can pair the current Worker with a previous release's site.
// Measure the downloaded artifact, never the videos in the source checkout.
const sizes = {};
for (const name of readdirSync('dist', {recursive: true}).sort()) {
  if (!name.endsWith('.mp4')) continue;
  const file = statSync(join('dist', name));
  if (file.isFile()) sizes['/' + name.split(sep).join('/')] = file.size;
}
mkdirSync('.wrangler', {recursive: true});
writeFileSync('.wrangler/video-sizes.json', JSON.stringify(sizes));

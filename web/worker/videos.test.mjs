// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {test} from 'node:test';
import {fileURLToPath} from 'node:url';
import worker from './videos.mjs';

const movie = Uint8Array.from({length: 41}, (_, i) => (i * 17) % 256);
const modified = 'Tue, 15 Dec 2026 07:00:00 GMT';

function source() {
  return new Response(movie, {headers: {
    'Content-Type': 'video/mp4',
    'Content-Length': String(movie.length),
    'ETag': '"this-version"',
    'Last-Modified': modified,
    'Cache-Control': 'public, max-age=0, must-revalidate',
  }});
}

function fetchVideo(range, {method = 'GET', validator, asset = source(), videoSizes} = {}) {
  const headers = new Headers();
  if (range) headers.set('Range', range);
  if (validator) headers.set('If-Range', validator);
  const request = new Request('https://example.org/media/ko/tour.mp4?v=123', {headers, method});
  return worker.fetch(request, {videoSizes, ASSETS: {fetch(req) {
    assert.equal(req.url, request.url);
    assert.equal(req.method, method);
    return asset;
  }}});
}

test('a media probe, seek, open end and suffix preserve the requested bytes', async () => {
  for (const [range, start, end] of [
    ['bytes=0-1', 0, 1],
    ['bytes=0-0', 0, 0],
    ['bytes=9-17', 9, 17],
    ['bytes=8-', 8, 40],
    ['bytes=40-99', 40, 40],
    ['bytes=-7', 34, 40],
    ['bytes=-80', 0, 40],
    ['BYTES=0-40', 0, 40],
  ]) {
    const response = await fetchVideo(range);
    assert.equal(response.status, 206, range);
    assert.equal(response.headers.get('Content-Range'), 'bytes ' + start + '-' + end + '/41');
    assert.equal(response.headers.get('Content-Length'), String(end - start + 1));
    assert.equal(response.headers.get('Content-Type'), 'video/mp4');
    assert.equal(response.headers.get('Accept-Ranges'), 'bytes');
    assert.equal(response.headers.get('ETag'), '"this-version"');
    assert.deepEqual(new Uint8Array(await response.arrayBuffer()), movie.slice(start, end + 1));
  }
});

test('requests beyond EOF and empty ranges report the current length', async () => {
  for (const range of ['bytes=-0', 'bytes=41-', 'bytes=24-8', 'bytes=999999999999999999999-']) {
    const response = await fetchVideo(range);
    assert.equal(response.status, 416);
    assert.equal(response.headers.get('Content-Range'), 'bytes */41');
    assert.equal((await response.arrayBuffer()).byteLength, 0);
  }
});

test('If-Range only allows matching strong entity tags or the modification date', async () => {
  for (const validator of ['"this-version"', modified]) {
    assert.equal((await fetchVideo('bytes=6-8', {validator})).status, 206);
  }
  for (const validator of ['W/"this-version"', '"previous"', 'Tue, 15 Dec 2026 06:00:00 GMT']) {
    const response = await fetchVideo('bytes=6-8', {validator});
    assert.equal(response.status, 200);
    assert.deepEqual(new Uint8Array(await response.arrayBuffer()), movie);
  }
});

test('ordinary GET, HEAD and unsupported range formats keep the full representation', async () => {
  for (const range of [undefined, 'items=2-5', 'bytes=-', 'bytes=2-5,8-12', 'bytes=abc']) {
    const response = await fetchVideo(range);
    assert.equal(response.status, 200);
    assert.equal(response.headers.get('Accept-Ranges'), 'bytes');
    assert.equal(response.headers.get('Content-Length'), '41');
    assert.equal(response.headers.get('Content-Range'), null);
    assert.deepEqual(new Uint8Array(await response.arrayBuffer()), movie);
  }
  const head = await fetchVideo('bytes=1-2', {method: 'HEAD', asset: new Response(null, {headers: source().headers})});
  assert.equal(head.status, 200);
  assert.equal(head.headers.get('Accept-Ranges'), 'bytes');
  assert.equal(head.headers.get('Content-Length'), '41');
  assert.equal(head.body, null);
});

test('preserve non-video assets, redirects, errors and native partial responses', async () => {
  for (const asset of [
    new Response('poster', {headers: {'Content-Type': 'image/jpeg'}}),
    new Response(null, {status: 304}),
    new Response('missing', {status: 404}),
    Response.redirect('https://example.org/ko/'),
    new Response('xx', {status: 206, headers: {'Content-Type': 'video/mp4', 'Content-Range': 'bytes 0-1/41'}}),
  ]) {
    assert.equal(await fetchVideo('bytes=0-1', {asset}), asset);
    assert.equal(asset.bodyUsed, false);
  }
});

test('build measures only deployed videos and replaces the index on each run', (t) => {
  const cwd = mkdtempSync(join(tmpdir(), 'tatami-assets-'));
  t.after(() => rmSync(cwd, {recursive: true, force: true}));
  const build = fileURLToPath(new URL('./index-assets.mjs', import.meta.url));
  const run = () => {
    execFileSync(process.execPath, [build], {cwd});
    return JSON.parse(readFileSync(join(cwd, '.wrangler/video-sizes.json'), 'utf8'));
  };
  mkdirSync(join(cwd, 'dist/media/ko'), {recursive: true});
  writeFileSync(join(cwd, 'dist/tour.mp4'), movie.slice(0, 19));
  writeFileSync(join(cwd, 'dist/media/ko/tour.mp4'), movie);
  writeFileSync(join(cwd, 'dist/media/ko/tour.jpg'), 'poster');
  writeFileSync(join(cwd, 'tour.mp4'), 'source');
  assert.deepEqual(run(), {'/tour.mp4': 19, '/media/ko/tour.mp4': 41});
  rmSync(join(cwd, 'dist/tour.mp4'));
  writeFileSync(join(cwd, 'dist/media/ko/tour.mp4'), movie.slice(0, 29));
  assert.deepEqual(run(), {'/media/ko/tour.mp4': 29});
});

test('a lengthless HEAD uses the deployed path without the query and honors native lengths', async () => {
  const videoSizes = {'/tour.mp4': 9, '/media/ko/tour.mp4': 41};
  const asset = new Response(null, {headers: {'Content-Type': 'video/mp4'}});
  const result = await fetchVideo(null, {asset, videoSizes, method: 'HEAD'});
  assert.equal(result.status, 200);
  assert.equal(result.headers.get('Content-Length'), '41');
  assert.equal(result.body, null);
  const native = await fetchVideo('bytes=5-7', {videoSizes: {'/media/ko/tour.mp4': 12}});
  assert.equal(native.headers.get('Content-Range'), 'bytes 5-7/41');
});

for (const indexed of [false, true]) {
  const lengthSource = indexed ? 'the build index' : 'Content-Length';
  test('a two-byte probe using ' + lengthSource + ' cancels the stream after one chunk', async () => {
    let pulls = 0;
    let cancelled = false;
    const stream = new ReadableStream({
      pull(controller) {
        pulls++;
        assert.equal(pulls, 1);
        controller.enqueue(movie.slice(0, 10));
      },
      cancel() { cancelled = true; },
    }, {highWaterMark: 0});
    const headers = indexed ? {'Content-Type': 'video/mp4'} : source().headers;
    const asset = new Response(stream, {headers});
    const videoSizes = indexed ? {'/media/ko/tour.mp4': movie.length} : undefined;
    const result = await fetchVideo('bytes=0-1', {asset, videoSizes});
    assert.equal(result.headers.get('Content-Range'), 'bytes 0-1/41');
    assert.deepEqual(new Uint8Array(await result.arrayBuffer()), movie.slice(0, 2));
    assert.equal(pulls, 1);
    assert.ok(cancelled);
  });
}

test('a range can cross chunks, and an interrupted file cannot produce a padded answer', async () => {
  function chunks(end) {
    return new Response(new ReadableStream({start(controller) {
      for (let i = 0; i < end; i += 4) controller.enqueue(movie.slice(i, Math.min(i + 4, end)));
      controller.close();
    }}), {headers: source().headers});
  }
  const result = await fetchVideo('bytes=19-32', {asset: chunks(41)});
  assert.deepEqual(new Uint8Array(await result.arrayBuffer()), movie.slice(19, 33));
  await assert.rejects(fetchVideo('bytes=19-32', {asset: chunks(25)}), /Video ended/);
});

test('a missing length is measured from the original, including an empty file', async () => {
  const asset = new Response(movie, {headers: {'Content-Type': 'video/mp4'}});
  const result = await fetchVideo('bytes=-3', {asset});
  assert.equal(result.headers.get('Content-Range'), 'bytes 38-40/41');
  assert.deepEqual(new Uint8Array(await result.arrayBuffer()), movie.slice(-3));
  const empty = new Response(null, {headers: {'Content-Type': 'video/mp4'}});
  const response = await fetchVideo('bytes=0-1', {asset: empty});
  assert.equal(response.status, 416);
  assert.equal(response.headers.get('Content-Range'), 'bytes */0');
});

test('root and localized movies keep their query and full URL when resolving a range', async () => {
  for (const path of ['/tour.mp4', '/workspace-keys.mp4', '/media/ko/desk.mp4', '/media/zh-Hant/borrow-placement.mp4']) {
    const target = 'https://example.org' + path + '?v=abc123';
    const request = new Request(target, {headers: {Range: 'bytes=4-12'}});
    const response = await worker.fetch(request, {ASSETS: {fetch(req) {
      assert.equal(req.url, target);
      return source();
    }}});
    assert.equal(response.status, 206);
    assert.equal(response.headers.get('Content-Range'), 'bytes 4-12/41');
    assert.deepEqual(new Uint8Array(await response.arrayBuffer()), movie.slice(4, 13));
  }
});

test('encoded bodies cannot be sliced at uncompressed offsets', async () => {
  const asset = source();
  asset.headers.set('Content-Encoding', 'gzip');
  assert.equal(await fetchVideo('bytes=0-2', {asset}), asset);
});

// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

// The asset binding currently returns a full MP4 even for WebKit's bytes=0-1
// probe. Stop reading after the requested interval and cap the output buffer
// at the size of that interval.
async function readBytes(body, start, end) {
  const reader = body.getReader();
  const bytes = new Uint8Array(end - start + 1);
  let offset = 0;
  try {
    while (offset <= end) {
      const {done, value} = await reader.read();
      if (done) throw new Error('Video ended before the advertised Content-Length');
      const first = Math.max(start, offset);
      const limit = Math.min(end + 1, offset + value.byteLength);
      if (first < limit) bytes.set(value.subarray(first - offset, limit - offset), first - start);
      offset += value.byteLength;
    }
    return bytes;
  } finally {
    await reader.cancel();
  }
}

function matchesVersion(validator, headers) {
  if (!validator) return true;
  if (validator.startsWith('"')) return validator === headers.get('ETag');
  return validator === headers.get('Last-Modified');
}

export default {
  async fetch(request, env) {
    const asset = await env.ASSETS.fetch(request);
    // Preserve native range handling, preconditions, redirects and errors.
    if (asset.status !== 200 || !['GET', 'HEAD'].includes(request.method)
        || asset.headers.get('Content-Type')?.split(';')[0].trim().toLowerCase() !== 'video/mp4'
        || (asset.headers.has('Content-Encoding') && asset.headers.get('Content-Encoding') !== 'identity')) {
      return asset;
    }

    const headers = new Headers(asset.headers);
    headers.set('Accept-Ranges', 'bytes');
    // The assets binding can omit Content-Length on both GET and HEAD.
    // Use the sizes bundled with these assets so a probe needs only one chunk.
    if (!headers.has('Content-Length')) {
      const size = env.videoSizes?.[new URL(request.url).pathname];
      if (Number.isSafeInteger(size)) headers.set('Content-Length', String(size));
    }
    const range = request.headers.get('Range')?.match(/^bytes=(\d*)-(\d*)$/i);
    // A malformed or multi-range header can be ignored with a complete 200.
    if (request.method === 'HEAD' || !range || (!range[1] && !range[2])
        || !matchesVersion(request.headers.get('If-Range'), headers)) {
      return new Response(asset.body, {headers});
    }

    const length = headers.get('Content-Length');
    const file = length !== null && /^\d+$/.test(length) ? null : await asset.blob();
    const size = file ? file.size : Number(length);
    const start = range[1] ? Number(range[1]) : Math.max(0, size - Number(range[2]));
    const end = range[1] && range[2] ? Math.min(Number(range[2]), size - 1) : size - 1;
    if (start > end) {
      if (!file) await asset.body?.cancel();
      headers.set('Content-Range', 'bytes */' + size);
      headers.set('Content-Length', '0');
      return new Response(null, {status: 416, headers});
    }

    headers.set('Content-Range', 'bytes ' + start + '-' + end + '/' + size);
    headers.set('Content-Length', String(end - start + 1));
    let body;
    if (file) body = file.slice(start, end + 1);
    else if (start === 0 && end === size - 1) body = asset.body;
    else body = await readBytes(asset.body, start, end);
    return new Response(body, {status: 206, headers});
  },
};

// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only
import videoSizes from '../../.wrangler/video-sizes.json';
import videos from './videos.mjs';

export default {
  fetch(request, env) {
    return videos.fetch(request, {ASSETS: env.ASSETS, videoSizes});
  },
};

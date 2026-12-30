// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import AppKit
import WebKit

/// Check the actual MP4s in a built site. A successful seek can precede the
/// first new frame by several seconds, so wait for a presentation callback.
private let checkPlayback = #"""
  const lang = document.documentElement.lang;
  const manifest = lang === 'en' ? 'demo-manifest.json' : '../media/' + lang + '/manifest.json';
  const response = await fetch(manifest);
  if (!response.ok || lang !== expectedLanguage) throw Error('Wrong language or missing manifest: ' + lang);
  const {assets} = await response.json();
  const players = Array.from(document.querySelectorAll('video'));
  if (!players.length || players.length !== assets.length || players.some(v => v.readyState !== 0))
    throw Error('Missing, duplicated or preloaded media');

  function jump(video, link, label) {
    const start = Number(link.dataset.time);
    const begin = performance.now();
    return new Promise((resolve, reject) => {
      const deadline = setTimeout(() => finish('No frame at the requested time'), 5000);
      let callback;
      function finish(message) {
        clearTimeout(deadline);
        video.cancelVideoFrameCallback(callback);
        video.removeEventListener('error', failed, true);
        video.pause();
        if (message) reject(Error(label + ' at ' + start + 's: ' + message));
        else resolve(Math.round(performance.now() - begin));
      }
      const failed = () => finish('Media error');
      function presented(_, frame) {
        if (!video.paused && !video.seeking && video.currentTime >= start &&
            frame.mediaTime >= start - 1/30 && frame.mediaTime < start + 1) {
          if (link.getAttribute('aria-current') !== 'step')
            return finish('Wrong transcript step on the first frame');
          finish(players.some(v => v !== video && !v.paused) ? 'More than one movie playing' : '');
        } else {
          callback = video.requestVideoFrameCallback(presented);
        }
      }
      video.addEventListener('error', failed, true);
      callback = video.requestVideoFrameCallback(presented);
      link.click();
    });
  }

  const elapsed = [];
  for (const {scene, steps} of assets) {
    const id = scene === 'tour' ? 'demo' : 'demo-' + scene;
    const panel = document.getElementById(id);
    const video = panel.querySelector('video');
    // A click on the tab would start playing the film before the cold seek.
    if (panel.hidden) {
      const tabs = Array.from(panel.closest('.demo-gallery').querySelectorAll('.demo-tab'));
      const from = tabs.findIndex(tab => tab.getAttribute('aria-selected') === 'true');
      const to = tabs.findIndex(tab => tab.getAttribute('aria-controls') === id);
      if (from < 0 || to < 0) throw Error('Missing tab for ' + scene);
      const delta = to > from ? 1 : -1;
      for (let i = from; i !== to; i += delta) {
        const key = delta > 0 ? 'ArrowRight' : 'ArrowLeft';
        tabs[i].dispatchEvent(new KeyboardEvent('keydown', {key, bubbles: true}));
      }
    }
    const list = panel.querySelector('.demo-walkthrough');
    const links = list.querySelectorAll('.demo-step');
    if (panel.hidden || video.readyState !== 0 || !links.length || links.length !== steps.length)
      throw Error('Unavailable or preloaded steps: ' + scene);
    list.open = true;
    // Start partway through, jump forward, then seek back to the opening.
    const middle = Math.floor(links.length / 2);
    const order = [...links.keys()];
    for (const i of [...order.slice(middle), ...order.slice(0, middle)]) {
      if (Number(links[i].dataset.time) !== steps[i].start)
        throw Error('Stale step: ' + scene + ' ' + i);
      elapsed.push(await jump(video, links[i], scene));
    }
    list.open = false;
  }
  return JSON.stringify({lang, width: innerWidth, films: players.length, steps: elapsed.length,
    slowestMilliseconds: Math.max(...elapsed)});
  """#

// MARK: - Page

@MainActor
private final class Page: NSObject, WKNavigationDelegate {

  // MARK: Internal

  func check(_ base: URL, language: String, width: CGFloat) async throws {
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    configuration.mediaTypesRequiringUserActionForPlayback = []
    let view = WKWebView(frame: CGRect(x: 0, y: 0, width: width, height: 900), configuration: configuration)
    view.navigationDelegate = self
    // Attach the view to a window so WebKit presents decoded video frames.
    let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = view
    window.setFrameOrigin(NSPoint(x: -14000, y: -14000))
    window.orderBack(nil)
    defer {
      view.stopLoading()
      window.close()
    }
    let folder = language == "en" ? base : base.appending(path: language)
    try await withCheckedThrowingContinuation { continuation in
      loading = continuation
      view.load(URLRequest(url: folder.appending(path: "index.html"), timeoutInterval: 20))
    }
    let result = try await view.callAsyncJavaScript(
      checkPlayback,
      arguments: ["expectedLanguage": language],
      in: nil,
      contentWorld: .page,
    )
    guard let result = result as? String else { throw CocoaError(.coderInvalidValue) }
    print(result)
  }

  func webView(_: WKWebView, didFinish _: WKNavigation!) {
    loading?.resume()
    loading = nil
  }

  func webView(_: WKWebView, didFail _: WKNavigation!, withError error: Error) {
    loading?.resume(throwing: error)
    loading = nil
  }

  func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
    webView(view, didFail: navigation, withError: error)
  }

  func webViewWebContentProcessDidTerminate(_ view: WKWebView) {
    webView(view, didFail: nil, withError: URLError(.networkConnectionLost))
  }

  // MARK: Private

  private var loading: CheckedContinuation<Void, Error>?

}

let arguments = CommandLine.arguments.dropFirst()
guard let root = arguments.first, let base = URL(string: root), ["http", "https"].contains(base.scheme) else {
  FileHandle.standardError.write(Data("Usage: audit-playback <preview URL> [locale ...]\n".utf8))
  exit(2)
}

let languages = arguments.count == 1 ? ["en", "ko", "ja", "zh-Hans", "zh-Hant"] : Array(arguments.dropFirst())
let application = NSApplication.shared
application.setActivationPolicy(.prohibited)
Task { @MainActor in
  do {
    for language in languages {
      for width: CGFloat in [1280, 390] {
        try await Page().check(base, language: language, width: width)
      }
    }
    exit(0)
  } catch {
    FileHandle.standardError.write(Data("Playback audit failed: \(error)\n".utf8))
    exit(1)
  }
}

application.run()

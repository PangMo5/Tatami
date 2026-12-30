// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

// Offline visual text checks; no live capture or permission changes.
import AVFoundation
import Foundation
import Vision

// MARK: - Cue

struct Cue: Decodable { let track: String
  let text: String
  let start: Double
  let end: Double
}

// MARK: - Timeline

struct Timeline: Decodable { let events: [Cue] }
func normalized(_ text: String) -> [Character] {
  Array(text.lowercased().filter { $0.isLetter || $0.isNumber })
}

func similarity(_ expected: String, _ observed: String) -> Double {
  let a = normalized(expected)
  let b = normalized(observed)
  guard !a.isEmpty else { return 1 }
  var previous = [Int](repeating: 0, count: b.count + 1)
  for character in a {
    var row = [Int](repeating: 0, count: b.count + 1)
    for (index, other) in b.enumerated() {
      row[index + 1] = character == other ? previous[index] + 1 : max(previous[index + 1], row[index])
    }
    previous = row
  }
  return Double(previous.last ?? 0) / Double(a.count)
}

var arguments = Array(CommandLine.arguments.dropFirst())
let cpuOnly = arguments.contains("--cpu-only")
arguments.removeAll { $0 == "--cpu-only" }
let openingOnly = arguments.contains("--opening-only")
arguments.removeAll { $0 == "--opening-only" }
let languages = ["en": "en-US", "ko": "ko-KR", "ja": "ja-JP", "zh-Hans": "zh-Hans", "zh-Hant": "zh-Hant"]
var locale = "en"
if let index = arguments.firstIndex(of: "--locale") {
  guard
    arguments.indices.contains(index + 1),
    languages[arguments[index + 1]] != nil
  else { fatalError("unsupported OCR locale") }
  locale = arguments[index + 1]
  arguments.removeSubrange(index...index + 1)
}

guard !arguments.isEmpty else { fatalError("usage: audit-video [--cpu-only] --locale <locale> <movie.mp4> ...") }
let files = arguments
Task {
  do {
    var report = [[String: Any]]()
    var failed = false
    for path in files {
      let url = URL(fileURLWithPath: path)
      let asset = AVURLAsset(url: url)
      let duration = CMTimeGetSeconds(try await asset.load(.duration))
      let timelineURL = url.deletingLastPathComponent().appendingPathComponent("evidence")
        .appendingPathComponent(url.deletingPathExtension().lastPathComponent + ".edited.timeline.json")
      let timeline = openingOnly ? Timeline(events: []) : try JSONDecoder().decode(
        Timeline.self,
        from: Data(contentsOf: timelineURL),
      )
      let captions = timeline.events.filter { $0.track == "caption" && !$0.text.isEmpty }
      let generator = AVAssetImageGenerator(asset: asset)
      generator.appliesPreferredTrackTransform = true
      generator.requestedTimeToleranceBefore = .zero
      generator.requestedTimeToleranceAfter = .zero
      let midpoints = captions.filter { $0.end - $0.start >= 0.4 }.map { (($0.start + $0.end) / 2 * 30).rounded() / 30 }
      let seconds = openingOnly ? [0.0] : Set(Array(stride(from: 0.0, to: duration, by: 1.0)) + midpoints).sorted()
      var samples = [[String: Any]]()
      var checks = [[String: Any]]()
      // Keep the request and its execution context alive for one ordered
      // sequence. A new movie starts with independent recognition state.
      let request = VNRecognizeTextRequest()
      request.recognitionLevel = .accurate
      if cpuOnly {
        if #available(macOS 14.0, *) {
          for (stage, devices) in try request.supportedComputeStageDevices {
            guard let cpu = devices.first(where: {
              if case .cpu = $0 {
                true
              } else {
                false
              }
            }) else {
              throw NSError(
                domain: "DemoLab.OCR",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "CPU execution is unavailable for OCR stage \(stage)"],
              )
            }
            request.setComputeDevice(cpu, for: stage)
          }
        } else {
          throw NSError(
            domain: "DemoLab.OCR",
            code: 2,
            userInfo: [NSLocalizedDescriptionKey: "Explicit OCR compute selection requires macOS 14 or later"],
          )
        }
      }
      request.recognitionLanguages = locale == "en" ? ["en-US"] : [languages[locale]!, "en-US"]
      let handler = VNSequenceRequestHandler()
      for second in seconds where second < duration {
        let (image, actual) = try await generator.image(at: CMTime(seconds: second, preferredTimescale: 600))
        let at = CMTimeGetSeconds(actual)
        do {
          try handler.perform([request], on: image)
        } catch {
          FileHandle.standardError.write(Data("OCR failed for \(url.lastPathComponent) at \(at)s\n".utf8))
          throw error
        }
        let observations = request.results ?? []
        let text = observations.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        let matches = [
          "would like to record",
          "grant access to this application",
          "permissions needed",
          "see what's new in macos",
          "wants to capture your screen",
          "화면 및 오디오를 기록하려고",
          "화면을 기록하려고",
          "画面の収録を求めています",
          "想要录制此电脑的屏幕",
          "想要錄製此電腦的螢幕",
        ]
        .filter { text.lowercased().contains($0) }
        if !matches.isEmpty {
          failed = true
        }
        samples.append(["second": at, "matches": matches, "text": text])
        if let cue = captions.last(where: { at >= $0.start + 0.15 && at <= $0.end - 0.15 }) {
          // Both export formats use the same 168 px heading band. The
          // chapter is centered near y=56 and the caption near y=104.
          // Exclude the chapter, the key column and the desktop below.
          let fragments = observations.filter { observation in
            let box = observation.boundingBox
            let baseline = (1 - box.midY) * CGFloat(image.height)
            return (78 ..< 168).contains(baseline) && box.midX * CGFloat(image.width) < 1460
          }
          .sorted { $0.boundingBox.midY > $1.boundingBox.midY }
          // Vision can split one caption into left/right fragments with
          // slightly different baselines. Read each line left to right.
          var lines = [[VNRecognizedTextObservation]]()
          for fragment in fragments {
            if let previous = lines.last?.first, abs(previous.boundingBox.midY - fragment.boundingBox.midY) < 0.012 {
              lines[lines.count - 1].append(fragment)
            } else {
              lines.append([fragment])
            }
          }
          let overlayText = lines.flatMap { $0.sorted { $0.boundingBox.minX < $1.boundingBox.minX } }
            .compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
          let score = similarity(cue.text, overlayText)
          let passed = score >= 0.70
          if !passed {
            failed = true
          }
          checks.append(["second": at, "expected": cue.text, "observed": overlayText, "matchRatio": score, "passed": passed])
        }
      }
      if !openingOnly {
        let measured = Set(checks.compactMap { $0["expected"] as? String })
        if captions.isEmpty || captions.contains(where: { !measured.contains($0.text) }) {
          failed = true
        }
      }
      report.append(["movie": path, "sampleIntervalSeconds": 1, "samples": samples, "captionChecks": checks])
    }
    let result: [String: Any] = [
      "locale": locale,
      "status": failed ? "failed" : "passed",
      "computeDevice": cpuOnly
        ? "cpu"
        : "automatic",
      "scope": "OCR samples at one-second intervals and caption midpoints check for permission prompts and readable captions. Review playback separately.",
      "movies": report,
    ]
    FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]))
    exit(failed ? 1 : 0)
  } catch {
    FileHandle.standardError.write(Data("audit-video: \(error)\n".utf8))
    exit(1)
  }
}

dispatchMain()

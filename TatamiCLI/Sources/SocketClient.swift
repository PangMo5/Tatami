// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Darwin
import Foundation
import TatamiCLIProtocol
import YYJSON

/// Minimal blocking client for the Tatami app's Unix domain socket.
/// One connection per request — the server replies once and closes.
enum SocketClient {
  enum Error: Swift.Error, CustomStringConvertible {
    case socket(Int32)
    case connect(Int32)
    case emptyResponse
    case pathTooLong

    var description: String {
      switch self {
      case .socket(let code): "socket() failed (errno=\(code))"
      case .connect(let code):
        "Could not connect to Tatami at \(CLIMessage.socketPath) (errno=\(code)). Is the app running?"
      case .pathTooLong: "Tatami socket path is too long."
      case .emptyResponse: "Empty response from Tatami app."
      }
    }
  }

  static func send(_ request: CLIMessage.Request) throws -> CLIMessage.Response {
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { throw Error.socket(errno) }
    defer { Darwin.close(fd) }

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(CLIMessage.socketPath.utf8)
    guard pathBytes.count < MemoryLayout.size(ofValue: addr.sun_path) else { throw Error.pathTooLong }
    withUnsafeMutablePointer(to: &addr.sun_path) { pathPtr in
      pathPtr.withMemoryRebound(to: CChar.self, capacity: pathBytes.count + 1) { dst in
        for (i, byte) in pathBytes.enumerated() { dst[i] = CChar(bitPattern: byte) }
        dst[pathBytes.count] = 0
      }
    }

    let connectResult = withUnsafePointer(to: &addr) { ptr -> Int32 in
      ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockAddr in
        Darwin.connect(fd, sockAddr, socklen_t(MemoryLayout<sockaddr_un>.size))
      }
    }
    guard connectResult == 0 else {
      throw Error.connect(errno)
    }

    var data = try YYJSONEncoder().encode(request)
    data.append(0x0A)
    // Loop over short writes (signal interruption) — a truncated JSON
    // line would fail to decode on the server side.
    data.withUnsafeBytes { (ptr: UnsafeRawBufferPointer) in
      guard let base = ptr.baseAddress else { return }
      var offset = 0
      while offset < ptr.count {
        let written = Darwin.write(fd, base.advanced(by: offset), ptr.count - offset)
        if written > 0 {
          offset += written
        } else if written < 0, errno == EINTR {
          continue
        } else {
          return
        }
      }
    }

    let responseBytes = try SocketLine.read(fd: fd, limit: 65_536)
    guard !responseBytes.isEmpty else { throw Error.emptyResponse }
    return try YYJSONDecoder().decode(CLIMessage.Response.self, from: responseBytes)
  }
}

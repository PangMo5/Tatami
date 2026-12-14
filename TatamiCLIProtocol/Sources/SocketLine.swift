// SPDX-FileCopyrightText: 2026 PangMo5 and contributors
// SPDX-License-Identifier: AGPL-3.0-only

import Darwin
import Foundation

/// The protocol allows a single request and response per connection. Each
/// side can therefore discard everything following the first newline.
package enum SocketLine {
  package static func read(fd: Int32, limit: Int, deadline: DispatchTime? = nil) throws -> Data {
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 4096)
    while true {
      if let deadline {
        let now = DispatchTime.now().uptimeNanoseconds
        guard now < deadline.uptimeNanoseconds else { throw POSIXError(.ETIMEDOUT) }
        let remaining = deadline.uptimeNanoseconds - now
        var descriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        let ready = poll(&descriptor, 1, Int32(clamping: (remaining + 999_999) / 1_000_000))
        if ready == 0 {
          throw POSIXError(.ETIMEDOUT)
        }
        if ready < 0 {
          if errno == EINTR {
            continue
          }
          throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
      }
      let count = buffer.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress, $0.count) }
      if count < 0 {
        if errno == EINTR {
          continue
        }
        throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
      }
      // Existing clients can finish a request by half-closing the socket.
      guard count > 0 else { return data }
      let end = buffer[..<count].firstIndex(of: 0x0a) ?? count
      guard data.count + end <= limit else { throw POSIXError(.EMSGSIZE) }
      data.append(contentsOf: buffer[..<end])
      if end < count {
        return data
      }
    }
  }
}

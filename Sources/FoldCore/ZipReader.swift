import Compression
import Foundation

enum ZipReader {
  private static let maximumEntrySize = 256 * 1024 * 1024

  static func entry(named name: String, in data: Data) -> Data? {
    let bytes = [UInt8](data)
    guard bytes.count >= 22 else { return nil }

    func u16(_ at: Int) -> Int? { at + 2 <= bytes.count ? Int(bytes[at]) | Int(bytes[at + 1]) << 8 : nil }
    func u32(_ at: Int) -> Int? {
      guard at + 4 <= bytes.count else { return nil }
      return Int(bytes[at]) | Int(bytes[at + 1]) << 8 | Int(bytes[at + 2]) << 16 | Int(bytes[at + 3]) << 24
    }

    var eocd: Int?
    var k = bytes.count - 22
    let floor = max(0, bytes.count - 22 - 65535)
    while k >= floor {
      if u32(k) == 0x06054b50 {
        eocd = k
        break
      }
      k -= 1
    }
    guard let eocd, let entries = u16(eocd + 10), var cursor = u32(eocd + 16) else { return nil }

    for _ in 0..<entries {
      guard u32(cursor) == 0x02014b50, let method = u16(cursor + 10), let compressed = u32(cursor + 20),
            let uncompressed = u32(cursor + 24), let nameLength = u16(cursor + 28), let extraLength = u16(cursor + 30),
            let commentLength = u16(cursor + 32), let localOffset = u32(cursor + 42),
            cursor + 46 + nameLength <= bytes.count else { return nil }
      let entryName = String(decoding: bytes[(cursor + 46)..<(cursor + 46 + nameLength)], as: UTF8.self)
      cursor += 46 + nameLength + extraLength + commentLength
      guard entryName == name else { continue }

      guard u32(localOffset) == 0x04034b50, let localName = u16(localOffset + 26), let localExtra = u16(localOffset + 28) else { return nil }
      let start = localOffset + 30 + localName + localExtra
      guard start + compressed <= bytes.count, uncompressed <= maximumEntrySize else { return nil }
      let payload = Array(bytes[start..<(start + compressed)])
      switch method {
      case 0:
        return Data(payload)
      case 8:
        guard uncompressed > 0 else { return Data() }
        var output = [UInt8](repeating: 0, count: uncompressed)
        let written = compression_decode_buffer(&output, uncompressed, payload, payload.count, nil, COMPRESSION_ZLIB)
        return written == uncompressed ? Data(output) : nil
      default:
        return nil
      }
    }
    return nil
  }
}

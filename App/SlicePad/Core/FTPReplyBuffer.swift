// FTPReplyBuffer.swift — SlicePad: byte-based line buffer for FTP replies.
//
// v1.3.2 crash fix. The 1.3.1 FTP uploader split the control channel's
// reply stream with String indices (range(of:) / removeSubrange on a
// mutating String, re-entered from the reply-waiter chain). On-device
// that trapped with EXC_BREAKPOINT in FTPUploader.drainBuffer via
// _StringGuts.validateCharacterIndex the moment the printer's first
// replies arrived (crash report 2026-11-15, SlicePad 1.3.1 build 5).
//
// This buffer works on raw bytes only: integer offsets into an array,
// no String indices anywhere. A line is decoded (lossily) only once it
// is complete, so a TCP chunk boundary inside a multi-byte character —
// or between the CR and the LF — cannot corrupt the framing or the
// decoding. Foundation only, so the harness tests it directly.

import Foundation

public struct FTPReplyBuffer {
    private var bytes: [UInt8] = []

    public init() {}

    public mutating func append(_ data: Data) {
        bytes.append(contentsOf: data)
    }

    /// Removes and returns the next complete reply line (CRLF or LF
    /// terminator stripped), or nil when no complete line is buffered.
    public mutating func nextLine() -> String? {
        guard let nl = bytes.firstIndex(of: 0x0A) else { return nil }
        var line = Array(bytes[..<nl])
        if line.last == 0x0D { line.removeLast() }
        bytes.removeFirst(nl + 1)
        return String(decoding: line, as: UTF8.self)
    }

    /// Bytes not yet consumed as a complete line.
    public var bufferedByteCount: Int { bytes.count }
}

/// True when an FTP reply line opens a multi-line reply ("220-...").
/// Safe replacement for indexing the fourth character of the line.
public func ftpReplyIsMultilineStart(_ line: String) -> Bool {
    line.count > 3 && line.dropFirst(3).hasPrefix("-")
}

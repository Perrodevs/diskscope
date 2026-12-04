import DiskCore
import Foundation
do {
    guard let path = CommandLine.arguments.dropFirst().first else { throw DiskError("Usage: diskbench DIRECTORY") }
    let index = try Scanner.scan(URL(fileURLWithPath:path))
    let s = index.info
    print("files=\(s.files) directories=\(s.folders) logical=\(s.logical) allocated=\(s.allocated) errors=\(s.errors) skipped=\(s.skipped) seconds=\(s.duration) files/s=\(Int(Double(s.files)/s.duration))")
} catch { print(error.localizedDescription); exit(1) }

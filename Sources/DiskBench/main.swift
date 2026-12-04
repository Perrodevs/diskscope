import DiskCore
import Foundation

do {
  let args = Array(CommandLine.arguments.dropFirst())
  guard let path = args.first else {
    throw DiskError("Usage: diskbench DIRECTORY [--export NEW_DIRECTORY]")
  }
  let url = URL(fileURLWithPath: path)
  let index = try Scanner.scan(url)
  let s = index.info
  let root = try index.entry(1)
  let clock = ContinuousClock()
  let layoutDuration = try clock.measure {
    if let root { for _ in 0..<20 { _ = try index.rings(root, depth: 4) } }
  }
  print(
    "files=\(s.files) directories=\(s.folders) logical=\(s.logical) allocated=\(s.allocated) errors=\(s.errors) skipped=\(s.skipped) seconds=\(s.duration) files/s=\(Int(Double(s.files)/s.duration)) layout20=\(layoutDuration)"
  )
  if args.count == 3 && args[1] == "--export" {
    let out = URL(fileURLWithPath: args[2], isDirectory: true)
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: false)
    let second = try Scanner.scan(url)
    for type in ReportType.allCases {
      let report = try Report(
        type, index: type == .comparison ? second : index, anonymous: true, history: [s])
      for format in ExportFormat.allCases {
        let dest = out.appendingPathComponent(
          type.rawValue.replacingOccurrences(of: " ", with: "-") + "." + format.rawValue)
        try report.data(format).write(to: dest, options: .withoutOverwriting)
      }
    }
  }
} catch {
  print(error.localizedDescription)
  exit(1)
}

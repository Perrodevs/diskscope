import SwiftUI
import DiskCore
struct Intelligence: View { let index:ScanIndex; @EnvironmentObject var m:Model; var body:some View { Text(m.page?.title ?? "") } }

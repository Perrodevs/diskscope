import SwiftUI
struct Management: View { @EnvironmentObject var m:Model; var body:some View { Text(m.page?.title ?? "") } }

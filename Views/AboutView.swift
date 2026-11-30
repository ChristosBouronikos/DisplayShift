// DisplayShift — instant display arrangement for macOS.
// Copyright (C) 2026 Christos Bouronikos
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program. If not, see <https://www.gnu.org/licenses/>.

import SwiftUI
import AppKit

struct AboutView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    AppIconView(size: 56)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("DisplayShift")
                            .font(.title2)
                            .fontWeight(.semibold)
                        Text("by Bouronikos Christos")
                            .font(.headline)
                        Text(versionText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Text("Move and rotate your external displays in the preview, then apply when the layout looks right. Undo restores the previous positions and rotations.")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)

                Divider()

                VStack(alignment: .leading, spacing: 12) {
                    Link(destination: URL(string: "https://cbouronikos.com")!) {
                        Label("cbouronikos.com", systemImage: "globe")
                    }
                    Link(destination: URL(string: "mailto:chrisbouronikos@gmail.com")!) {
                        Label("chrisbouronikos@gmail.com", systemImage: "envelope")
                    }
                }
                .font(.callout)

                Link(destination: URL(string: "https://paypal.me/christosbouronikos")!) {
                    Label("Donate with PayPal", systemImage: "heart")
                }
                .buttonStyle(.borderedProminent)

                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    Text("No analytics or telemetry. Your display settings stay on your Mac.")
                    Text("Licensed under the GNU General Public License v3.0 (GPL-3.0). Copyright (C) 2026 Christos Bouronikos.")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "0.1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "Version \(version) (\(build))"
    }
}

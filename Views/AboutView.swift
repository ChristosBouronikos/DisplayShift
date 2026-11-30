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
        VStack(spacing: 10) {
            AppIconView(size: 64)

            Text("DisplayShift")
                .font(.title2)
                .fontWeight(.semibold)

            Text(versionText)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("DisplayShift rearranges your MacBook display and one external monitor into four presets — instantly, from the menu bar or a global keyboard shortcut. Undo restores the previous layout.")
                .font(.callout)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)

            Divider()
                .padding(.vertical, 2)

            VStack(alignment: .leading, spacing: 8) {
                Label {
                    Text("Works entirely offline. No analytics, no telemetry, no network access.")
                } icon: {
                    Image(systemName: "lock.shield")
                }

                Label {
                    Text("Licensed under the GNU General Public License v3.0 (GPL-3.0). Copyright (C) 2026 Christos Bouronikos.")
                } icon: {
                    Image(systemName: "doc.text")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "0.1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "Version \(version) (\(build))"
    }
}

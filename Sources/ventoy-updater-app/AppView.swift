import SwiftUI
import VentoyUpdaterCore

struct AppView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            List(model.entries) { row in
                RowView(row: row, model: model)
            }
            Divider()
            footer
        }
        .frame(minWidth: 860, minHeight: 520)
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.volumeName.map { "Ventoy volume: \($0)" } ?? "No Ventoy volume")
                    .font(.headline)
                if model.volumeName != nil {
                    Text("\(model.humanSize(model.freeBytes)) free")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button("Rescan") { Task { await model.scan() } }
                .disabled(model.busy)
            Button(model.hasChecked ? "Recheck updates" : "Check for updates") {
                Task { await model.checkAll() }
            }
            .disabled(model.busy || model.entries.isEmpty)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let progress = model.downloadProgress {
                let expected = progress.expected ?? 0
                let fraction = expected > 0 ? Double(progress.written) / Double(expected) : 0
                ProgressView(value: min(max(fraction, 0), 1))
                Text("Downloading… \(model.humanSize(progress.written))" +
                     (expected > 0 ? " / \(model.humanSize(expected))" : ""))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(model.status)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private extension AppModel {
    var hasChecked: Bool {
        entries.contains { !$0.state.isUncheckedLike }
    }
}

extension UpdateState {
    var isUncheckedLike: Bool {
        switch self {
        case .unchecked, .unknown, .noUpdateSource, .plainFile: return true
        default: return false
        }
    }
}

struct RowView: View {
    let row: Row
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(row.parsed.displayName).font(.headline)
                    if !row.parsed.version.isEmpty {
                        Text("v\(row.parsed.version)").font(.subheadline).foregroundStyle(.secondary)
                    } else if case .upToDate(let matched) = row.state {
                        // Version-less files (GitHub "latest"): the matched release's
                        // version IS the stick file's version, once the digest agrees.
                        Text("v\(matched.version)").font(.subheadline).foregroundStyle(.secondary)
                    }
                    if !row.parsed.arch.isEmpty {
                        Text(row.parsed.arch).font(.caption2).padding(3)
                            .background(RoundedRectangle(cornerRadius: 4).fill(Color.blue.opacity(0.12)))
                    }
                    if !row.parsed.variant.isEmpty {
                        Text(row.parsed.variant).font(.caption2).padding(3)
                            .background(RoundedRectangle(cornerRadius: 4).fill(Color.purple.opacity(0.10)))
                    }
                    Text(model.humanSize(row.parsed.sizeBytes)).font(.caption2).padding(3)
                        .background(RoundedRectangle(cornerRadius: 4).fill(Color.gray.opacity(0.10)))
                    if row.state == .plainFile {
                        Text("file").font(.caption2).padding(3)
                            .background(RoundedRectangle(cornerRadius: 4).fill(Color.teal.opacity(0.12)))
                    }
                    Button("Delete…") { Task { await model.delete(row) } }
                        .controlSize(.small)
                        .disabled(model.busy)
                    if let newest = row.state.newest {
                        Button("Download to…") { Task { await model.save(newest) } }
                            .controlSize(.small)
                            .disabled(model.busy)
                            .help("Download \(newest.fileName) to a folder of your choice")
                    }
                }
                Text(row.parsed.fileName).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 10) {
                    stateView
                    if case .updateAvailable(let newest, _) = row.state {
                        Button("Download") { Task { await model.download(row, newest) } }
                            .disabled(model.busy)
                    }
                }
                // Secondary offer: stay on LTS when the newest release is not one.
                if case .updateAvailable(_, let lts?) = row.state {
                    HStack(spacing: 10) {
                        Text("or LTS: v\(lts.version)").font(.caption).foregroundStyle(.secondary)
                        Button("Download LTS") { Task { await model.download(row, lts) } }
                            .controlSize(.small)
                            .disabled(model.busy)
                        Button("Download LTS to…") { Task { await model.save(lts) } }
                            .controlSize(.small)
                            .disabled(model.busy)
                            .help("Download \(lts.fileName) to a folder of your choice")
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private var stateView: some View {
        switch row.state {
        case .unchecked:
            Text("").foregroundStyle(.secondary)
        case .checking:
            Text("checking…").font(.caption).foregroundStyle(.secondary)
        case .upToDate:
            Text("up to date").font(.caption).foregroundStyle(.green)
        case .updateAvailable(let candidate, _):
            let size = candidate.sizeBytes.map { " · \(model.humanSize($0))" } ?? ""
            Text("update: v\(candidate.version)\(size)")
                .font(.caption).fontWeight(.semibold).foregroundStyle(.orange)
        case .noMatchingRelease:
            Text("no matching release at source").font(.caption).foregroundStyle(.secondary)
        case .noUpdateSource:
            Text("no update source").font(.caption).foregroundStyle(.secondary)
        case .unknown:
            Text("unrecognized").font(.caption).foregroundStyle(.secondary)
        case .plainFile:
            Text("").foregroundStyle(.secondary)
        case .checkFailed(let message):
            Text("check failed: \(message)").font(.caption).foregroundStyle(.red)
        }
    }
}

import SwiftUI

enum InboxDetailPresentation: Identifiable, Equatable {
    case handoff(InboxHandoff)
  case token(String)

    var id: String {
        switch self {
        case .handoff(let handoff): return "handoff:\(handoff.id)"
        case .token(let token): return "token:\(token)"
        }
    }
}

struct InboxDetailView: View {
    @ObservedObject var viewModel: InboxViewModel
    let presentation: InboxDetailPresentation
    let onDismiss: () -> Void

    @Environment(\.dismiss) private var dismiss

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    var body: some View {
        NavigationStack {
            ZStack {
                BrainBreakingTheme.ink.ignoresSafeArea()
                ScrollView {
                    detailContent
                        .padding()
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { close() }
                }
            }
        }
        .accessibilityIdentifier("inbox.detail")
    }

    private var title: String {
        switch presentation {
        case .handoff(let handoff): return handoff.title
        case .token: return "Handoff link"
        }
    }

  @ViewBuilder
  private var detailContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch presentation {
            case .handoff(let handoff):
                handoffFields(handoff)
            case .token:
                Text("Import this handoff into your vault.")
                    .foregroundStyle(BrainBreakingTheme.muted)
            }

            if let actionError = viewModel.actionError {
                Text(actionError)
                    .font(.subheadline)
                    .foregroundStyle(BrainBreakingTheme.accent)
            }

            if let name = viewModel.lastImportedSecretName, importSucceeded {
                Text("Imported as “\(name)”")
                    .font(.subheadline)
                    .foregroundStyle(BrainBreakingTheme.muted)
            }

            if showsImportButton {
                Button(action: importTapped) {
                    if isImportInProgress {
                        HStack(spacing: 6) {
                            ProgressView()
                            Text("Importing…")
                        }
                    } else {
                        Text("Import")
                    }
                }
                    .buttonStyle(AccentButtonStyle())
                    .disabled(isImportInProgress)
                    .accessibilityIdentifier("inbox.detail.import")
                    .accessibilityLabel(importButtonTitle)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func handoffFields(_ handoff: InboxHandoff) -> some View {
        Group {
            if let from = handoff.createdByEmail {
                labeledRow("From", from)
            }
            labeledRow("Status", handoff.status)
            if let delivery = handoff.delivery {
                labeledRow("Delivery", delivery)
            }
            labeledRow("Received", Self.dateFormatter.string(from: handoff.createdAt))
            labeledRow("Expires", Self.dateFormatter.string(from: handoff.expiresAt))
            if let message = handoff.message, !message.isEmpty {
                labeledRow("Message", message)
            }
        }
    }

    private func labeledRow(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(BrainBreakingTheme.muted)
            Text(value)
                .foregroundStyle(BrainBreakingTheme.sand)
        }
    }

    private var showsImportButton: Bool {
        switch presentation {
        case .handoff(let handoff):
            return viewModel.canImport(handoff) && !importSucceeded
        case .token:
            return !importSucceeded
        }
    }

    private var importSucceeded: Bool {
        viewModel.lastImportedSecretName != nil && viewModel.actionError == nil
    }

    private var isImportInProgress: Bool {
        switch presentation {
        case .handoff(let handoff):
            return viewModel.isImportingID == handoff.id
        case .token(let token):
            return viewModel.isImportingID == "token:\(token)"
        }
    }

    private var importButtonTitle: String {
        isImportInProgress ? "Importing…" : "Import"
    }

    private func importTapped() {
        Task {
            let ok: Bool
            switch presentation {
            case .handoff(let handoff):
                ok = await viewModel.importHandoff(id: handoff.id)
            case .token(let token):
                ok = await viewModel.importHandoffByToken(token)
            }
            if ok {
                try? await Task.sleep(for: .milliseconds(600))
                close()
            }
        }
    }

    private func close() {
        onDismiss()
        dismiss()
    }
}
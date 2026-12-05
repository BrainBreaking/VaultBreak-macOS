import SwiftUI

enum SheetSourceMode: String, CaseIterable, Identifiable {
    case blank
    case secret

    var id: String { rawValue }

    var label: String {
        switch self {
        case .blank: return "Blank"
        case .secret: return "Stored secret"
        }
    }
}

struct CreateHandoffSheet: View {
    @ObservedObject var viewModel: ConsoleHandoffsViewModel
    let secrets: [SecretMetadata]
    @Binding var isPresented: Bool
    var initialMode: SheetSourceMode = .blank
    var initialSecretID: String = ""

    @State private var title = ""
    @State private var mode: SheetSourceMode = .blank
    @State private var selectedSecretID = ""
    @State private var blankSecret = ""
    @State private var recipientEmail = ""
    @State private var oneTime = true
    @State private var expiresInHours = 24
    @FocusState private var titleFocused: Bool

    private var canCreate: Bool {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty, !viewModel.isCreating else { return false }
        switch mode {
        case .blank:
            return !blankSecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .secret:
            return !selectedSecretID.isEmpty
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New handoff")
                .font(.headline)

            TextField("Title", text: $title)
                .textFieldStyle(.roundedBorder)
                .focused($titleFocused)

            Picker("Source", selection: $mode) {
                ForEach(SheetSourceMode.allCases) { option in
                    Text(option.label).tag(option)
                }
            }
            .pickerStyle(.segmented)

            switch mode {
            case .blank:
                VStack(alignment: .leading, spacing: 4) {
                    Text("Secret value")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextEditor(text: $blankSecret)
                        .font(.body.monospaced())
                        .frame(minHeight: 80, maxHeight: 120)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
                        )
                }
            case .secret:
                Picker("Secret", selection: $selectedSecretID) {
                    Text("Select a secret").tag("")
                    ForEach(secrets) { secret in
                        Text(secret.name).tag(secret.id)
                    }
                }
                .disabled(secrets.isEmpty)
                if secrets.isEmpty {
                    Text("No stored secrets — use Blank or add secrets in the vault.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            TextField("Recipient email (optional)", text: $recipientEmail)
                .textFieldStyle(.roundedBorder)
                .help("partner@example.com")

            Toggle("One-time retrieve", isOn: $oneTime)

            Stepper("Expires in \(expiresInHours) hours", value: $expiresInHours, in: 1 ... 168)

            if let createError = viewModel.createError {
                Text(createError)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("Cancel") {
                    isPresented = false
                    viewModel.createError = nil
                }
                .keyboardShortcut(.cancelAction)
                Button("Create") {
                    Task {
                        let expiresAt = Calendar.current.date(
                            byAdding: .hour,
                            value: expiresInHours,
                            to: Date()
                        )
                        let ok = await viewModel.createHandoff(
                            title: title,
                            mode: mode,
                            secretID: selectedSecretID,
                            blankSecret: blankSecret,
                            expiresAt: expiresAt,
                            oneTime: oneTime,
                            recipientEmail: recipientEmail
                        )
                        if ok {
                            isPresented = false
                        }
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!canCreate)
            }
        }
        .padding(20)
        .frame(width: 420)
        .onAppear {
            mode = initialMode
            selectedSecretID = initialSecretID
            if selectedSecretID.isEmpty, initialMode == .secret, let first = secrets.first {
                selectedSecretID = first.id
            }
            titleFocused = true
        }
    }
}
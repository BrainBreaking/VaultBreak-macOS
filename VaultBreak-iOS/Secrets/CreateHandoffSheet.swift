import SwiftUI
import UniformTypeIdentifiers

private enum HandoffSheetSource: String, CaseIterable, Identifiable {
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

private enum BlankPayloadMode: String, CaseIterable, Identifiable {
    case single
    case map

    var id: String { rawValue }

    var label: String {
        switch self {
        case .single: return "Single secret"
        case .map: return "Key / value"
        }
    }
}

private struct EntryRow: Identifiable {
    let id = UUID()
    var key = ""
    var value = ""
}

struct CreateHandoffSheet: View {
    @ObservedObject var viewModel: SecretsViewModel
    let secret: SecretMetadata?
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var message = ""
    @State private var mode: HandoffSheetSource = .blank
    @State private var blankMode: BlankPayloadMode = .single
    @State private var selectedSecretID = ""
    @State private var blankSecret = ""
    @State private var entries = [EntryRow()]
    @State private var attachment: HandoffAttachment?
    @State private var attachmentName: String?
    @State private var localFileError: String?
    @State private var recipientEmail = ""
    @State private var oneTime = true
    @State private var expiresAt = Date().addingTimeInterval(24 * 60 * 60)
    @State private var showFileImporter = false

    private var expiryRange: ClosedRange<Date> {
        let now = Date()
        let max = now.addingTimeInterval(TimeInterval(HandoffPayloadLimits.maxTTLHours) * 60 * 60)
        return now...max
    }

    private var secretCharCount: Int {
        switch blankMode {
        case .single:
            return blankSecret.count
        case .map:
            return entries.reduce(0) { $0 + $1.value.count }
        }
    }

    private var overCharLimit: Bool {
        switch blankMode {
        case .single:
            return blankSecret.count > HandoffPayloadLimits.maxSecretChars
        case .map:
            let filled = entries.filter {
                !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            if filled.count > HandoffPayloadLimits.maxEntries { return true }
            if entries.contains(where: { $0.value.count > HandoffPayloadLimits.maxSecretChars }) {
                return true
            }
            return secretCharCount > HandoffPayloadLimits.maxTotalSecretChars
        }
    }

    private var canCreate: Bool {
        guard viewModel.lastHandoffURL == nil else { return false }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty, !viewModel.isCreatingHandoff else { return false }
        switch mode {
        case .secret:
            return !selectedSecretID.isEmpty
        case .blank:
            guard !overCharLimit else { return false }
            switch blankMode {
            case .single:
                let hasSecret = !blankSecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                return hasSecret || attachment != nil
            case .map:
                let hasValue = entries.contains {
                    !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }
                return hasValue || attachment != nil
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 12) {
                        field("Title") {
                            TextField("Title", text: $title)
                                .textFieldStyle(.roundedBorder)
                        }

                        field("Message") {
                            TextField("Optional note for the recipient", text: $message, axis: .vertical)
                                .lineLimit(2 ... 4)
                                .textFieldStyle(.roundedBorder)
                        }

                        field("Source") {
                            Picker("Source", selection: $mode) {
                                ForEach(HandoffSheetSource.allCases) { option in
                                    Text(option.label).tag(option)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .tint(BrainBreakingTheme.accent)
                        }

                        switch mode {
                        case .blank:
                            blankFields
                        case .secret:
                            secretPicker
                        }

                        field("Recipient") {
                            TextField("partner@example.com", text: $recipientEmail)
                                .textFieldStyle(.roundedBorder)
                                .textInputAutocapitalization(.never)
                                .keyboardType(.emailAddress)
                                .autocorrectionDisabled()
                        }

                        Toggle(isOn: $oneTime) {
                            Label("One-time retrieve", systemImage: "lock.open.fill")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(BrainBreakingTheme.sand)
                        }
                        .tint(BrainBreakingTheme.accent)

                        field("Expires") {
                            DatePicker(
                                "Expires",
                                selection: $expiresAt,
                                in: expiryRange,
                                displayedComponents: [.date, .hourAndMinute]
                            )
                            .labelsHidden()
                            .tint(BrainBreakingTheme.accent)
                        }
                    }
                    .padding(16)
                    .background(BrainBreakingTheme.surface, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(BrainBreakingTheme.border, lineWidth: 1)
                    )

                    if let badge = viewModel.lastHandoffDeliveryBadge {
                        Text(badge)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(BrainBreakingTheme.sand)
                    }
                    if let url = viewModel.lastHandoffURL {
                        ShareLink(item: url) {
                            Label("Share link", systemImage: "square.and.arrow.up")
                                .font(.subheadline.weight(.medium))
                        }
                        .tint(BrainBreakingTheme.accent)
                    }
                    if let handoffError = viewModel.handoffError {
                        errorLine(handoffError)
                    }
                    if let localFileError {
                        errorLine(localFileError)
                    }
                }
                .padding(16)
            }
            .background(BrainBreakingTheme.ink)
            .navigationTitle("New handoff")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        guard !viewModel.isCreatingHandoff else { return }
                        viewModel.acknowledgeHandoff()
                        dismiss()
                    }
                    .disabled(viewModel.isCreatingHandoff)
                    .foregroundStyle(BrainBreakingTheme.sand)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await submit() }
                    } label: {
                        if viewModel.isCreatingHandoff {
                            HStack(spacing: 6) {
                                ProgressView()
                                    .tint(BrainBreakingTheme.accent)
                                Text("Creating…")
                            }
                        } else {
                            Text("Create")
                        }
                    }
                    .disabled(!canCreate)
                    .foregroundStyle(canCreate ? BrainBreakingTheme.accent : BrainBreakingTheme.muted)
                    .accessibilityLabel(viewModel.isCreatingHandoff ? "Creating…" : "Create")
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.item],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case let .success(urls):
                    guard let url = urls.first else { return }
                    loadAttachment(from: url)
                case .failure:
                    clearAttachment(errorText: "Couldn’t read that file.")
                }
            }
            .interactiveDismissDisabled(viewModel.isCreatingHandoff)
            .onAppear {
                if let secret {
                    mode = .secret
                    selectedSecretID = secret.id
                    if title.isEmpty {
                        title = secret.name
                    }
                } else {
                    mode = .blank
                }
                expiresAt = Date().addingTimeInterval(24 * 60 * 60)
            }
        }
    }

    private var secretPicker: some View {
        field("Secret") {
            Picker("Secret", selection: $selectedSecretID) {
                Text("Select a secret").tag("")
                ForEach(viewModel.secrets) { item in
                    Text(item.name).tag(item.id)
                }
            }
            .labelsHidden()
            .disabled(viewModel.secrets.isEmpty)
            if viewModel.secrets.isEmpty {
                Text("No stored secrets — use Blank or add secrets in the vault.")
                    .font(.caption)
                    .foregroundStyle(BrainBreakingTheme.muted)
            }
        }
    }

    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(BrainBreakingTheme.muted)
            content()
        }
    }

    private func errorLine(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.caption)
            .foregroundStyle(.red)
    }

    @ViewBuilder
    private var blankFields: some View {
        field("Payload") {
            Picker("Payload", selection: $blankMode) {
                ForEach(BlankPayloadMode.allCases) { option in
                    Text(option.label).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .tint(BrainBreakingTheme.accent)
        }

        switch blankMode {
        case .single:
            field("Secret value") {
                TextEditor(text: $blankSecret)
                    .font(.body.monospaced())
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(minHeight: 80)
                    .background(BrainBreakingTheme.ink, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(BrainBreakingTheme.border, lineWidth: 1)
                    )
            }
            Text("Shared once — not saved to your vault.")
                .font(.caption)
                .foregroundStyle(BrainBreakingTheme.muted)
        case .map:
            VStack(alignment: .leading, spacing: 6) {
                ForEach($entries) { $row in
                    HStack(spacing: 6) {
                        TextField("Key", text: $row.key)
                            .textFieldStyle(.roundedBorder)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("Value", text: $row.value)
                            .textFieldStyle(.roundedBorder)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button {
                            entries.removeAll { $0.id == row.id }
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .tint(BrainBreakingTheme.muted)
                        .disabled(entries.count <= 1)
                    }
                }
                Button {
                    entries.append(EntryRow())
                } label: {
                    Label("Add field", systemImage: "plus")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(BrainBreakingTheme.sand)
                .disabled(entries.count >= HandoffPayloadLimits.maxEntries)
            }
        }

        HStack(spacing: 6) {
            Text("\(secretCharCount)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(overCharLimit ? Color.red : BrainBreakingTheme.muted)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    (overCharLimit ? Color.red : Color.secondary).opacity(0.15),
                    in: Capsule()
                )
            Text("characters")
                .font(.caption)
                .foregroundStyle(overCharLimit ? Color.red : BrainBreakingTheme.muted)
        }

        attachmentPicker
    }

    private var attachmentPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button { showFileImporter = true } label: {
                    Label("Attach file", systemImage: "paperclip")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(BrainBreakingTheme.sand)
                if let name = attachmentName {
                    Label(name, systemImage: "doc")
                        .font(.caption)
                        .foregroundStyle(BrainBreakingTheme.sand)
                        .lineLimit(1)
                    Button {
                        attachment = nil
                        attachmentName = nil
                        localFileError = nil
                    } label: {
                        Label("Remove", systemImage: "xmark")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .tint(BrainBreakingTheme.muted)
                }
            }
            Text("pem, crt, cer, key, p12, pfx, env, json, txt, yaml, yml, conf, cfg — up to 128 KB")
                .font(.caption)
                .foregroundStyle(BrainBreakingTheme.muted)
        }
    }

    private func submit() async {
        let rows: [[String: String]]? = (mode == .blank && blankMode == .map)
            ? entries.map { ["key": $0.key, "value": $0.value] }
            : nil
        let secretText = (mode == .blank && blankMode == .single) ? blankSecret : ""
        let file = mode == .blank ? attachment : nil
        _ = await viewModel.createHandoff(
            title: title,
            source: mode == .blank ? .blank : .secret,
            secretID: selectedSecretID,
            blankSecret: secretText,
            recipientEmail: recipientEmail,
            oneTime: oneTime,
            expiresAt: expiresAt,
            message: message,
            entries: rows,
            attachment: file
        )
    }

    private func loadAttachment(from url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }
        let ext = url.pathExtension.lowercased()
        guard HandoffPayloadLimits.allowedExtensions.contains(ext) else {
            localFileError = "That file type isn’t allowed."
            return
        }
        do {
            let data = try HandoffPayloadLimits.readBoundedFile(at: url)
            guard !data.isEmpty else {
                clearAttachment(errorText: "Couldn’t read that file.")
                return
            }
            guard data.count <= HandoffPayloadLimits.maxAttachmentBytes else {
                clearAttachment(errorText: "Attachment must be 128 KB or smaller.")
                return
            }
            let preferred = UTType(filenameExtension: ext)?.preferredMIMEType ?? "application/octet-stream"
            let mime = HandoffPayloadLimits.allowedMimes.contains(preferred)
                ? preferred
                : "application/octet-stream"
            attachment = HandoffAttachment(
                name: url.lastPathComponent,
                mime: mime,
                dataBase64: data.base64EncodedString(),
                size: data.count
            )
            attachmentName = url.lastPathComponent
            localFileError = nil
        } catch {
            clearAttachment(errorText: "Couldn’t read that file.")
        }
    }

    private func clearAttachment(errorText: String) {
        attachment = nil
        attachmentName = nil
        localFileError = errorText
    }
}

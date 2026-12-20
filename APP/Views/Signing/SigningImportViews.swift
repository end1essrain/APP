import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SigningIPAPickerSheet: View {
    let onPick: (URL) -> Void
    let onImportFile: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(ThemeManager.self) var themeManager

    @State private var decryptedItems: [DecryptedFileItem] = []

    var body: some View {
        NavigationView {
            List {
                if decryptedItems.isEmpty {
                    emptyState
                } else {
                    ForEach(decryptedItems) { item in
                        Button {
                            onPick(item.url)
                            dismiss()
                        } label: {
                            DecryptedIPARow(item: item)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Color.clear)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .glassListBackground()
            .navigationTitle("sign_choose_ipa".localized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("cancel".localized) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        onImportFile()
                        dismiss()
                    } label: {
                        Image(systemName: "doc.badge.plus")
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
        .onAppear { reloadDecrypted() }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "lock.open.display")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(themeManager.textSecondary)
            Text("sign_ipa_decrypted_empty".localized)
                .font(.app(size: 12, weight: .semibold))
            Text("sign_ipa_decrypted_hint".localized)
                .font(.app(size: 9.5))
                .foregroundStyle(themeManager.textSecondary)
                .multilineTextAlignment(.center)
            HStack {
                Button {
                    onImportFile()
                    dismiss()
                } label: {
                    Text("sign_from_files".localized)
                        .font(.app(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .fixedSize()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.black)
                        )
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.vertical, 24)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private func reloadDecrypted() {
        let manager = FileManager.default
        let folder = DecryptedFilesView.folderURL
        try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let urls = (try? manager.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]
        )) ?? []
        let artifacts = DecryptArtifactIndex.load(in: folder)
        let artifactMap = Dictionary(artifacts.map { ($0.outputName, $0) }) { first, _ in first }
        decryptedItems = urls
            .filter { $0.pathExtension.lowercased() == "ipa" }
            .map { url in
                let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                return DecryptedFileItem(
                    url: url,
                    size: Int64(values?.fileSize ?? 0),
                    modified: values?.contentModificationDate ?? .distantPast,
                    artifact: artifactMap[url.lastPathComponent]
                )
            }
            .sorted { $0.modified > $1.modified }
    }
}

private struct DecryptedIPARow: View {
    @Environment(ThemeManager.self) var themeManager
    let item: DecryptedFileItem
    @State private var icon: UIImage?

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                if let icon {
                    Image(uiImage: icon)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "lock.open.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(themeManager.accentForeground)
                }
            }
            .frame(width: 34, height: 34)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(themeManager.accentColor.opacity(icon == nil ? 0.12 : 0))
            )
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .onAppear(perform: loadIcon)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(item.displayName)
                        .font(.app(size: 14, weight: .semibold))
                        .foregroundStyle(themeManager.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if item.isPartial {
                        Text("sign_ipa_partial".localized)
                            .font(.app(size: 7, weight: .bold))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.orange.opacity(0.12)))
                    }
                }
                Text("\(item.sizeText) · \(item.dateText)")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(themeManager.textSecondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }

    private func loadIcon() {
        if let cached = SigningHistoryIconStore.shared.cachedImage(for: item.url) {
            icon = cached
            return
        }
        SigningHistoryIconStore.shared.image(for: item.url) { image in
            icon = image
        }
    }
}

struct CertificateImportSheet: View {
    let fileName: String
    let onImport: (String, String) throws -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(ThemeManager.self) var themeManager

    @State private var password = ""
    @State private var displayName = ""
    @State private var errorMessage: String?
    @State private var isWorking = false

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 10) {
                        Image(systemName: "key.horizontal.fill")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(themeManager.accentForeground)
                            .frame(width: 38, height: 38)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(themeManager.accentColor.opacity(0.12))
                            )
                        VStack(alignment: .leading, spacing: 2) {
                            Text(fileName)
                                .font(.app(size: 13, weight: .semibold))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Text("sign_import_cert_hint".localized)
                                .font(.app(size: 10))
                                .foregroundStyle(themeManager.textSecondary)
                        }
                    }

                    field(title: "sign_p12_password".localized, placeholder: "sign_p12_password_placeholder".localized) {
                        SecureField("sign_p12_password_placeholder".localized, text: $password)
                            .textContentType(.password)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    field(title: "sign_p12_display_name".localized, placeholder: "sign_p12_display_name_placeholder".localized) {
                        TextField("sign_p12_display_name_placeholder".localized, text: $displayName)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.app(size: 11))
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Button {
                        importCertificate()
                    } label: {
                        HStack(spacing: 6) {
                            if isWorking {
                                ProgressView()
                                    .progressViewStyle(.circular)
                                    .tint(.white)
                                    .scaleEffect(0.8)
                            } else {
                                Image(systemName: "checkmark.seal.fill")
                            }
                            Text("sign_import_action".localized)
                        }
                        .font(.app(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(LinearGradient(colors: [themeManager.accentColor.hdrAccent, themeManager.accentColor.opacity(0.72)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(isWorking)
                }
                .padding(16)
            }
            .background {
                LiquidGlassBackdrop()
                    .environment(themeManager)
            }
            .navigationTitle("sign_import_cert_title".localized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("cancel".localized) { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
        .presentationDetents([.medium])
    }

    private func field<Content: View>(title: String, placeholder: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.app(size: 10, weight: .semibold))
                .foregroundStyle(themeManager.textSecondary)
            content()
                .font(.app(size: 14))
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .themedGlassCard(cornerRadius: 10)
        }
    }

    private func importCertificate() {
        isWorking = true
        errorMessage = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            do {
                try onImport(password, displayName)
                isWorking = false
                dismiss()
            } catch {
                isWorking = false
                errorMessage = error.localizedDescription
            }
        }
    }
}


struct CertificateBundleImportSheet: View {
    let onSave: (Data, String, Data, String, String, String) throws -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(ThemeManager.self) private var themeManager

    @State private var p12Data: Data?
    @State private var p12FileName = ""
    @State private var profileData: Data?
    @State private var profileFileName = ""
    @State private var password = ""
    @State private var note = ""
    private enum ImportKind { case p12, profile }
    @State private var activePicker: ImportKind?
    @State private var showFileImporter = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var canSave: Bool {
        p12Data != nil && profileData != nil && !isSaving
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    fileBox(
                        title: "P12 证书",
                        subtitle: p12FileName.isEmpty ? "选择 .p12 文件" : p12FileName,
                        icon: "key.horizontal.fill",
                        isSelected: p12Data != nil
                    ) {
                        activePicker = .p12
                        showFileImporter = true
                    }

                    fileBox(
                        title: "描述文件",
                        subtitle: profileFileName.isEmpty ? "选择 .mobileprovision 文件" : profileFileName,
                        icon: "doc.badge.gearshape.fill",
                        isSelected: profileData != nil
                    ) {
                        activePicker = .profile
                        showFileImporter = true
                    }

                    VStack(alignment: .leading, spacing: 7) {
                        Text("P12 密码")
                            .font(.app(size: 12, weight: .semibold))
                            .foregroundStyle(themeManager.textPrimary)
                        SecureField("请输入 P12 密码", text: $password)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(.horizontal, 12)
                            .padding(.vertical, 12)
                            .background(RoundedRectangle(cornerRadius: 12).fill(themeManager.fillTertiary))
                    }
                    .padding(13)
                    .background(RoundedRectangle(cornerRadius: 15).fill(themeManager.subtleFill(0.04)))

                    VStack(alignment: .leading, spacing: 7) {
                        Text("备注")
                            .font(.app(size: 12, weight: .semibold))
                            .foregroundStyle(themeManager.textPrimary)
                        TextField("给这组证书添加备注（可选）", text: $note)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(.horizontal, 12)
                            .padding(.vertical, 12)
                            .background(RoundedRectangle(cornerRadius: 12).fill(themeManager.fillTertiary))
                    }
                    .padding(13)
                    .background(RoundedRectangle(cornerRadius: 15).fill(themeManager.subtleFill(0.04)))

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.app(size: 11))
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 3)
                    }

                    Text("保存前会同时校验 P12 密码、证书团队 ID 和描述文件中的证书指纹；匹配成功后才会一起导入。")
                        .font(.app(size: 10))
                        .foregroundStyle(themeManager.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 3)
                }
                .padding(16)
            }
            .background {
                LiquidGlassBackdrop()
                    .environment(themeManager)
            }
            .navigationTitle("导入证书")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        save()
                    } label: {
                        if isSaving {
                            ProgressView()
                        } else {
                            Text("保存")
                                .fontWeight(.semibold)
                        }
                    }
                    .disabled(!canSave)
                }
            }
        }
        .sheet(isPresented: $showFileImporter) {
            CertificateFilePicker { url in
                let isP12: Bool
                switch activePicker {
                case .p12: isP12 = true
                case .profile: isP12 = false
                case .none: return
                }
                loadImportedFile(url, isP12: isP12)
                activePicker = nil
                showFileImporter = false
            }
            .ignoresSafeArea()
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func fileBox(
        title: String,
        subtitle: String,
        icon: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(isSelected ? .green : themeManager.accentColor)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 11).fill(themeManager.accentColor.opacity(0.10)))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.app(size: 12, weight: .semibold))
                        .foregroundStyle(themeManager.textPrimary)
                    Text(subtitle)
                        .font(.app(size: 10))
                        .foregroundStyle(themeManager.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 4)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "plus.circle")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(isSelected ? .green : themeManager.accentColor)
            }
            .padding(13)
            .background(RoundedRectangle(cornerRadius: 15).fill(themeManager.subtleFill(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(themeManager.hairline(0.08), lineWidth: 0.7))
            .contentShape(RoundedRectangle(cornerRadius: 15))
        }
        .buttonStyle(.plain)
    }

    private func loadImportedFile(_ url: URL, isP12: Bool) {
        do {
            let expectedExtension = isP12 ? "p12" : "mobileprovision"
            guard url.pathExtension.lowercased() == expectedExtension else {
                errorMessage = isP12
                    ? "请选择 .p12 格式的证书文件。"
                    : "请选择 .mobileprovision 格式的描述文件。"
                return
            }
            // UIDocumentPicker 的 .import 模式会先把文件复制到 App 沙盒，
            // 读取时不再依赖外部文件提供器的 security-scoped URL。
            let data = try Data(contentsOf: url)
            guard !data.isEmpty else {
                errorMessage = "所选文件为空。"
                return
            }
            if isP12 {
                p12Data = data
                p12FileName = url.lastPathComponent
            } else {
                profileData = data
                profileFileName = url.lastPathComponent
            }
            errorMessage = nil
        } catch {
            errorMessage = "读取文件失败：\\(error.localizedDescription)"
        }
    }

    private func save() {
        guard let p12Data, let profileData, !isSaving else { return }
        isSaving = true
        errorMessage = nil
        do {
            try onSave(p12Data, p12FileName, profileData, profileFileName, password, note)
            SoundEffects.play(.rise)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            isSaving = false
        }
    }
}


/// 使用 UIDocumentPicker 的导入模式，将所选文件复制进 App 沙盒。
/// 避免把外部文件提供器的安全作用域 URL 交给上层视图延迟读取。
private struct CertificateFilePicker: UIViewControllerRepresentable {
    let onPick: (URL) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(documentTypes: ["public.data"], in: .import)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        picker.shouldShowFileExtensions = true
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let onPick: (URL) -> Void

        init(onPick: @escaping (URL) -> Void) {
            self.onPick = onPick
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { return }
            onPick(url)
        }
    }
}

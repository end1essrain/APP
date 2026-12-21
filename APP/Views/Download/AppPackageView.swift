import SwiftUI
import UIKit

/// Unified package library: all source IPAs live under Original IPA, while
/// decrypted artifacts are shown separately. The dedicated Decrypt tab is
/// intentionally not part of this screen.
struct AppPackageView: View {
    @Environment(ThemeManager.self) private var themeManager
    @StateObject private var decryptStore = DecryptInboxStore.shared
    @ObservedObject private var signingHistoryStore = SigningHistoryStore.shared

    @State private var selectedCategory = 0
    @State private var searchText = ""
    @State private var originalFiles: [URL] = []
    @State private var decryptedFiles: [DecryptedFileItem] = []
    @State private var showImporter = false
    @State private var importFailures: [String] = []
    @State private var shareItem: ShareFile?
    @State private var recheckMessage: String?
    @State private var pendingDeleteURL: URL?
    @State private var pendingDeleteDecrypted: DecryptedFileItem?
    @State private var consoleJob: DecryptJob?
    @State private var selectedDetail: PackageDetailDestination?
    @State private var selectedSignedRecord: SigningHistoryRecord?
    @State private var pendingDeleteSigned: SigningHistoryRecord?
    @State private var signedLocationURL: URL?
    @State private var isInstallingSigned = false

    private var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private var filteredOriginals: [URL] {
        originalFiles.filter { url in
            guard !searchText.isEmpty else { return true }
            let metadata = IPAMetadata.read(at: url)
            return [metadata?.appName ?? "", metadata?.version ?? "",
                    metadata?.bundleIdentifier ?? "", url.lastPathComponent]
                .contains { $0.localizedCaseInsensitiveContains(searchText) }
        }
    }

    private var filteredDecrypted: [DecryptedFileItem] {
        decryptedFiles.filter { item in
            guard !searchText.isEmpty else { return true }
            return [item.artifact?.appName ?? "", item.displayName, item.name, item.artifact?.bundleIdentifier ?? ""]
                .contains { $0.localizedCaseInsensitiveContains(searchText) }
        }
    }

    private var signedFileCount: Int {
        signingHistoryStore.records.filter { $0.isHidden != true && signingHistoryStore.fileExists(for: $0) }.count
    }

    private var filteredSignedRecords: [SigningHistoryRecord] {
        signingHistoryStore.records.filter { record in
            guard record.isHidden != true, signingHistoryStore.fileExists(for: record) else { return false }
            guard !searchText.isEmpty else { return true }
            return [record.displayName, record.bundleId, record.version, record.outputName]
                .contains { $0.localizedCaseInsensitiveContains(searchText) }
        }
    }

    var body: some View {
        packageLifecycleView
    }

    private var packageNavigationView: some View {
        ZStack {
            LiquidGlassBackdrop()
                .environment(themeManager)
                .ignoresSafeArea()

            packageList
        }
        .navigationTitle("应用包")
        .navigationBarTitleDisplayMode(.large)
        .navigationDestination(item: $selectedDetail) { destination in
            packageDetailView(destination)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showImporter = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .semibold))
                }
                .accessibilityLabel("导入 IPA")
            }
        }
        .sheet(isPresented: $showImporter) {
            DocumentPicker(types: [.item], allowsMultipleSelection: true) { urls in
                showImporter = false
                Task {
                    let failures = await decryptStore.importIPAs(from: urls, autoStart: false)
                    if !failures.isEmpty { importFailures = failures }
                    await refreshFiles()
                }
            }
        }
        .sheet(item: $shareItem) { item in
            ActivityView(items: [item.url])
        }
        .sheet(item: $consoleJob) { job in
            PackageDecryptConsoleSheet(
                job: job,
                accentColor: themeManager.accentColor,
                onCancel: { decryptStore.cancel(job) },
                onShare: {
                    if let output = job.outputURL {
                        shareItem = ShareFile(url: output)
                    }
                }
            )
            .environment(themeManager)
        }


    private var packageDialogsView: some View {
        packageNavigationView
        .alert("导入结果", isPresented: Binding(
            get: { !importFailures.isEmpty },
            set: { if !$0 { importFailures = [] } }
        )) {
            Button("好", role: .cancel) { importFailures = [] }
        } message: {
            Text(importFailures.joined(separator: "\n"))
        }
        .alert("检查结果", isPresented: Binding(
            get: { recheckMessage != nil },
            set: { if !$0 { recheckMessage = nil } }
        )) {
            Button("好", role: .cancel) { recheckMessage = nil }
        } message: {
            Text(recheckMessage ?? "")
        }
        .confirmationDialog(
            selectedSignedRecord?.displayName ?? "已签名 IPA",
            isPresented: Binding(
                get: { selectedSignedRecord != nil },
                set: { if !$0 { selectedSignedRecord = nil } }
            ),
            presenting: selectedSignedRecord
        ) { record in
            let url = signingHistoryStore.outputURL(for: record)
            if signingHistoryStore.fileExists(for: record) {
                Button("添加安装", systemImage: "arrow.down.app") { installSigned(record) }
                Button("详情", systemImage: "info.circle") {
                    selectedDetail = PackageDetailDestination(url: url, appName: record.displayName, isDecrypted: false, isSigned: true)
                }
                Button("分享", systemImage: "square.and.arrow.up") {
                    FileActivityPresenter.shared.presentShare(fileURL: url)
                }
                Button("查看文件位置", systemImage: "folder") { signedLocationURL = url }
            }
            Button("删除", systemImage: "trash", role: .destructive) { pendingDeleteSigned = record }
            Button("取消", role: .cancel) { selectedSignedRecord = nil }
        } message: { record in
            Text(record.outputName)
        }
    }

    private var packageSignedDialogsView: some View {
        packageDialogsView
        .confirmationDialog(
            "删除已签名 IPA？",
            isPresented: Binding(
                get: { pendingDeleteSigned != nil },
                set: { if !$0 { pendingDeleteSigned = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("删除", role: .destructive) {
                if let record = pendingDeleteSigned, !signingHistoryStore.delete(record) {
                    recheckMessage = "删除已签名 IPA 失败，请稍后重试。"
                }
                pendingDeleteSigned = nil
            }
            Button("取消", role: .cancel) { pendingDeleteSigned = nil }
        } message: {
            Text(pendingDeleteSigned?.outputName ?? "")
        }
        .alert("文件位置", isPresented: Binding(
            get: { signedLocationURL != nil },
            set: { if !$0 { signedLocationURL = nil } }
        )) {
            Button("复制路径") {
                if let url = signedLocationURL {
                    UIPasteboard.general.string = url.path
                }
                signedLocationURL = nil
            }
            Button("好", role: .cancel) { signedLocationURL = nil }
        } message: {
            Text(signedLocationURL?.path ?? "")
        }
    }

    private var packageDeleteDialogsView: some View {
        packageSignedDialogsView
        .confirmationDialog(
            pendingDeleteDecrypted == nil ? "删除原始 IPA？" : "删除已解密 IPA？",
            isPresented: Binding(
                get: { pendingDeleteURL != nil || pendingDeleteDecrypted != nil },
                set: {
                    if !$0 {
                        pendingDeleteURL = nil
                        pendingDeleteDecrypted = nil
                    }
                }
            ),
            titleVisibility: .visible
        ) {
            Button(
                pendingDeleteDecrypted == nil ? "删除原始 IPA" : "删除已解密 IPA",
                role: .destructive
            ) {
                if let item = pendingDeleteDecrypted {
                    try? FileManager.default.removeItem(at: item.url)
                    DecryptArtifactIndex.remove(
                        outputName: item.url.lastPathComponent,
                        in: DecryptedFilesView.folderURL
                    )
                    NotificationCenter.default.post(name: NSNotification.Name("DecryptedFilesChanged"), object: nil)
                } else if let url = pendingDeleteURL {
                    performDeleteOriginal(url)
                }
                pendingDeleteURL = nil
                pendingDeleteDecrypted = nil
                Task { await refreshFiles() }
            }
            Button("取消", role: .cancel) {
                pendingDeleteURL = nil
                pendingDeleteDecrypted = nil
            }
        } message: {
            Text(pendingDeleteDecrypted?.url.lastPathComponent ?? pendingDeleteURL?.lastPathComponent ?? "")
        }
    }

    private var packageLifecycleView: some View {
        packageDeleteDialogsView
        .task {
            signingHistoryStore.refresh()
            await refreshFiles()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("DecryptedFilesChanged"))) { _ in
            Task { await refreshFiles() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("DecryptJobsChanged"))) { _ in
            Task { await refreshFiles() }
        }
    }
    }

    private var packageList: some View {
        List {
            packageSearchAndCategory
            selectedPackageSection
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.clear)
    }

    private var packageSearchAndCategory: some View {
        Section {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(themeManager.textSecondary)
                TextField("搜索名称、版本或 Bundle ID", text: $searchText)
                    .font(.app(size: 15))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(themeManager.textSecondary.opacity(0.10), in: Capsule())

            Picker("应用包分类", selection: $selectedCategory) {
                Text("原始 IPA（\\(originalFiles.count)）").tag(0)
                Text("已解密（\\(decryptedFiles.count)）").tag(1)
                Text("已签名（\\(signedFileCount)）").tag(2)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0))
    }

    @ViewBuilder
    private var selectedPackageSection: some View {
        if selectedCategory == 0 {
            originalSection
        } else if selectedCategory == 1 {
            decryptedSection
        } else {
            signedSection
        }
    }

    private func packageDetailView(_ destination: PackageDetailDestination) -> some View {
        let destinationMetadata = IPAMetadata.read(at: destination.url)
        let artifact: DecryptArtifact? = destination.isDecrypted
            ? DecryptArtifactIndex.load(in: DecryptedFilesView.folderURL)
                .first(where: { $0.outputName == destination.url.lastPathComponent })
            : nil

        let relatedJob: DecryptJob?
        if destination.isDecrypted {
            relatedJob = decryptStore.jobs.first(where: {
                $0.outputURL?.standardizedFileURL == destination.url.standardizedFileURL
            }) ?? decryptStore.jobs.first(where: {
                $0.url.lastPathComponent == artifact?.sourceName
            }) ?? decryptStore.jobs.first(where: {
                guard let metadata = destinationMetadata else { return false }
                return $0.metadata.bundleIdentifier == metadata.bundleIdentifier
                    && $0.metadata.version == metadata.version
            })
        } else if destination.isSigned {
            relatedJob = nil
        } else {
            relatedJob = decryptJob(for: destination.url)
        }

        let hasOutput = relatedJob?.state == .completed
            && relatedJob?.outputURL.map { FileManager.default.fileExists(atPath: $0.path) } == true
        let isProtectedPackage = destination.isDecrypted || destination.isSigned

        return IPADetailsView(
            ipaURL: destination.url,
            appName: destination.appName,
            embedsInNavigationStack: false,
            isDecryptedFile: destination.isDecrypted,
            hasDecryptedOutput: hasOutput,
            onDecrypt: isProtectedPackage ? nil : { decrypt(destination.url) },
            onViewDecryptedResult: relatedJob == nil ? nil : { consoleJob = relatedJob },
            onReDecrypt: isProtectedPackage ? nil : { reDecrypt(destination.url) },
            onRecheck: isProtectedPackage ? nil : { recheck(destination.url) },
            onDelete: {
                if destination.isSigned {
                    pendingDeleteSigned = signingHistoryStore.records.first(where: {
                        $0.outputName == destination.url.lastPathComponent
                    })
                } else if destination.isDecrypted {
                    pendingDeleteDecrypted = decryptedFiles.first(where: {
                        $0.url.standardizedFileURL == destination.url.standardizedFileURL
                    })
                } else {
                    pendingDeleteURL = destination.url
                }
            }
        )
        .environment(themeManager)
    }

    @ViewBuilder
    private var originalSection: some View {
        if filteredOriginals.isEmpty {
            Section {
                packageEmpty(
                    title: searchText.isEmpty ? "暂无原始 IPA" : "没有匹配的 IPA",
                    message: searchText.isEmpty ? "点击右上角 ＋ 导入 IPA，下载完成的应用也会显示在这里。" : "试试其他名称、版本或 Bundle ID。",
                    symbol: "shippingbox"
                )
            }
            .listRowBackground(Color.clear)
        } else {
            Section {
                ForEach(filteredOriginals, id: \.path) { url in
                    originalRow(url)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
                }
            } footer: {
                Text("原始 IPA 是处理来源，可能已加密，也可能本来就未加密。")
                    .font(.app(size: 12))
                    .foregroundStyle(themeManager.textSecondary)
                    .padding(.top, 14)
            }
            .listRowBackground(Color.clear)
        }
    }

    @ViewBuilder
    private var decryptedSection: some View {
        if filteredDecrypted.isEmpty {
            Section {
                packageEmpty(
                    title: searchText.isEmpty ? "暂无已解密 IPA" : "没有匹配的 IPA",
                    message: searchText.isEmpty ? "在「原始 IPA」中长按应用并选择「解密 IPA」，完成后会显示在这里。" : "试试其他名称或 Bundle ID。",
                    symbol: "lock.open"
                )
            }
            .listRowBackground(Color.clear)
        } else {
            Section {
                ForEach(filteredDecrypted) { item in
                    decryptedRow(item)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
                }
            }
        }
    }

    @ViewBuilder
    private var signedSection: some View {
        if filteredSignedRecords.isEmpty {
            Section {
                packageEmpty(
                    title: searchText.isEmpty ? "暂无已签名 IPA" : "没有匹配的 IPA",
                    message: searchText.isEmpty ? "签名成功的 IPA 会自动保存在这里。" : "试试其他名称、版本或 Bundle ID。",
                    symbol: "checkmark.seal"
                )
            }
            .listRowBackground(Color.clear)
        } else {
            Section {
                ForEach(filteredSignedRecords) { record in
                    signedRow(record)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
                }
            }
        }
    }

    private func signedRow(_ record: SigningHistoryRecord) -> some View {
        let url = signingHistoryStore.outputURL(for: record)
        let metadata = IPAMetadata.read(at: url)
        let displayName = metadata?.appName.isEmpty == false ? metadata!.appName : record.displayName
        let version = metadata?.version.isEmpty == false ? metadata!.version : record.version
        let size = fileSize(url)
        return Button {
            selectedSignedRecord = record
        } label: {
            HStack(spacing: 12) {
                packageIcon(metadata?.iconPNG)
                VStack(alignment: .leading, spacing: 4) {
                    Text(displayName)
                        .font(.app(size: 16, weight: .semibold))
                        .foregroundStyle(themeManager.textPrimary)
                        .lineLimit(1)
                    Text([version.isEmpty ? "" : "v\(version)", size].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.app(size: 13))
                        .foregroundStyle(themeManager.textSecondary)
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.seal.fill")
                        Text("已签名")
                        Text("·")
                        Text(record.date.formatted(date: .abbreviated, time: .shortened))
                    }
                    .font(.app(size: 12))
                    .foregroundStyle(.green)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(themeManager.textSecondary.opacity(0.65))
            }
            .padding(14)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("添加安装", systemImage: "arrow.down.app") { installSigned(record) }
            Button("详情", systemImage: "info.circle") {
                selectedDetail = PackageDetailDestination(url: url, appName: displayName, isDecrypted: false, isSigned: true)
            }
            Button("分享", systemImage: "square.and.arrow.up") {
                FileActivityPresenter.shared.presentShare(fileURL: url)
            }
            Button("查看文件位置", systemImage: "folder") { signedLocationURL = url }
            Button("删除", systemImage: "trash", role: .destructive) { pendingDeleteSigned = record }
            Button("取消", systemImage: "xmark", role: .cancel) { }
        }
    }

    private func installSigned(_ record: SigningHistoryRecord) {
        let url = signingHistoryStore.outputURL(for: record)
        guard signingHistoryStore.fileExists(for: record),
              let info = try? SigningIPAInfo.read(url: url) else {
            recheckMessage = "无法读取已签名 IPA，请检查文件是否完整。"
            return
        }
        guard info.bundleIdentifier != Bundle.main.bundleIdentifier else {
            AppPresenter.shared.present(alert: AppAlert(
                title: "sign_install_self_title".localized,
                message: "sign_history_install_self".localized
            ))
            return
        }
        guard !isInstallingSigned else { return }
        isInstallingSigned = true
        Task { @MainActor in
            defer { isInstallingSigned = false }
            do {
                try await SigningInstaller.install(ipaURL: url)
                TopBannerPresenter.shared.show(TopBanner(
                    message: "sign_install_handed_off".localized,
                    systemImage: "checkmark.seal.fill"
                ))
            } catch {
                AppPresenter.shared.present(alert: AppAlert(
                    title: "sign_error_title".localized,
                    message: error.localizedDescription
                ))
            }
        }
    }

    private func packageEmpty(title: String, message: String, symbol: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(themeManager.textSecondary.opacity(0.7))
            Text(title)
                .font(.app(size: 16, weight: .semibold))
                .foregroundStyle(themeManager.textPrimary)
            Text(message)
                .font(.app(size: 12))
                .foregroundStyle(themeManager.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
    }

    private func originalRow(_ url: URL) -> some View {
        let metadata = IPAMetadata.read(at: url)
        let name = metadata?.appName ?? url.deletingPathExtension().lastPathComponent
        let version = metadata?.version ?? ""
        let size = fileSize(url)
        let job = decryptJob(for: url)
        let hasDecryptedOutput: Bool = {
            guard job?.state == .completed, let output = job?.outputURL else { return false }
            return FileManager.default.fileExists(atPath: output.path)
        }()
        let status = hasDecryptedOutput
            ? "已解密·请查看"
            : (job?.state == .running ? "解密中" : (job?.state == .failed ? "解密失败" : "原始 IPA"))

        return Button {
            selectedDetail = PackageDetailDestination(url: url, appName: name, isDecrypted: false)
        } label: {
            HStack(spacing: 12) {
                packageIcon(metadata?.iconPNG)
                VStack(alignment: .leading, spacing: 4) {
                    Text(name)
                        .font(.app(size: 16, weight: .semibold))
                        .foregroundStyle(themeManager.textPrimary)
                        .lineLimit(1)
                    Text([version.isEmpty ? "" : "v\(version)", size].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.app(size: 13))
                        .foregroundStyle(themeManager.textSecondary)
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        Image(systemName: hasDecryptedOutput ? "checkmark.circle.fill" : "lock.fill")
                        Text(status)
                    }
                    .font(.app(size: 12))
                    .foregroundStyle(hasDecryptedOutput ? .green : themeManager.textSecondary)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(themeManager.textSecondary.opacity(0.65))
            }
            .padding(14)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                pendingDeleteURL = url
            } label: {
                VStack(spacing: 5) {
                    Image(systemName: "trash.fill")
                        .font(.system(size: 17, weight: .semibold))
                    Text("delete".localized)
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .tint(.red)
            .disabled(job?.state == .running)
        }
        .contextMenu {
            Button("解密 IPA", systemImage: "lock.open") { decrypt(url) }
                .disabled(job?.state == .running)
            Button("保存原始 IPA", systemImage: "folder") {
                FileActivityPresenter.shared.presentSaveToFiles(fileURL: url)
            }
            Button("分享原始 IPA", systemImage: "square.and.arrow.up") {
                FileActivityPresenter.shared.presentShare(fileURL: url)
            }
            Button("重新检查", systemImage: "arrow.triangle.2.circlepath") {
                recheck(url)
            }
            Button("删除原始 IPA", systemImage: "trash", role: .destructive) {
                pendingDeleteURL = url
            }
            .disabled(job?.state == .running)
        }
    }

    private func decryptedRow(_ item: DecryptedFileItem) -> some View {
        let metadata = IPAMetadata.read(at: item.url)
        let artifactName = item.artifact?.appName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let metadataName = metadata?.appName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let bundleIdentifier = metadata?.bundleIdentifier ?? item.artifact?.bundleIdentifier ?? ""
        let displayName = [metadataName, artifactName, item.displayName].first {
            !$0.isEmpty && $0 != bundleIdentifier
        } ?? item.displayName
        return Button {
            selectedDetail = PackageDetailDestination(url: item.url, appName: displayName, isDecrypted: true)
        } label: {
            HStack(spacing: 12) {
                packageIcon(metadata?.iconPNG)
                VStack(alignment: .leading, spacing: 4) {
                    Text(displayName)
                    .font(.app(size: 16, weight: .semibold))
                    .foregroundStyle(themeManager.textPrimary)
                    .lineLimit(1)
                Text(item.sizeText)
                    .font(.app(size: 13))
                    .foregroundStyle(themeManager.textSecondary)
                Text(item.isPartial ? "部分解密" : "已解密")
                    .font(.app(size: 12))
                    .foregroundStyle(item.isPartial ? .orange : .green)
            }
            Spacer()
            Button {
                shareItem = ShareFile(url: item.url)
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .foregroundStyle(themeManager.accentColor)
            }
            .buttonStyle(.plain)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(themeManager.textSecondary.opacity(0.65))
        }
            .padding(14)
            .background(themeManager.surfacePrimary, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                pendingDeleteDecrypted = item
            } label: {
                VStack(spacing: 5) {
                    Image(systemName: "trash.fill")
                        .font(.system(size: 17, weight: .semibold))
                    Text("delete".localized)
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .tint(.red)
        }
        .contextMenu {
            Button("分享已解密 IPA", systemImage: "square.and.arrow.up") {
                FileActivityPresenter.shared.presentShare(fileURL: item.url)
            }
            Button("保存已解密 IPA", systemImage: "folder") {
                FileActivityPresenter.shared.presentSaveToFiles(fileURL: item.url)
            }
            Button("删除 IPA", systemImage: "trash", role: .destructive) {
                pendingDeleteDecrypted = item
            }
        }
    }

    @ViewBuilder
    private func packageIcon(_ data: Data?) -> some View {
        if let data, let image = AppImageDownsampler.downsampledImage(from: data, maxPixel: 128) {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 58, height: 58)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        } else {
            Image(systemName: "app.fill")
                .font(.system(size: 26))
                .foregroundStyle(themeManager.accentColor)
                .frame(width: 58, height: 58)
                .background(themeManager.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private func fileSize(_ url: URL) -> String {
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        return bytes > 0 ? ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) : ""
    }

    private func decrypt(_ url: URL) {
        let metadata = IPAMetadata.read(at: url)
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        let existingJob = decryptJob(for: url)

        if let existingJob {
            if existingJob.state != .completed || existingJob.outputURL.map({ !FileManager.default.fileExists(atPath: $0.path) }) != false {
                decryptStore.start(existingJob)
            }
            consoleJob = existingJob
            return
        }

        Task { @MainActor in
            let failures = await decryptStore.importIPAs(from: [url], autoStart: false)
            if !failures.isEmpty {
                importFailures = failures
                return
            }
            let importedJob = decryptStore.jobs.first { job in
                job.metadata.bundleIdentifier == metadata?.bundleIdentifier &&
                job.metadata.version == metadata?.version &&
                job.size == size
            }
            guard let importedJob else {
                await refreshFiles()
                return
            }
            consoleJob = importedJob
            decryptStore.start(importedJob)
            await refreshFiles()
        }
    }

    private func reDecrypt(_ url: URL) {
        if let existingJob = decryptJob(for: url) {
            decryptStore.start(existingJob)
            consoleJob = existingJob
        } else {
            decrypt(url)
        }
    }

    private func decryptJob(for url: URL) -> DecryptJob? {
        let metadata = IPAMetadata.read(at: url)
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        return decryptStore.jobs.first { job in
            if job.url.standardizedFileURL == url.standardizedFileURL { return true }
            guard let metadata, !metadata.bundleIdentifier.isEmpty else { return false }
            return job.metadata.bundleIdentifier == metadata.bundleIdentifier &&
                job.metadata.version == metadata.version &&
                job.size == size
        }
    }

    private func recheck(_ url: URL) {
        if let metadata = IPAMetadata.read(at: url) {
            recheckMessage = "IPA 文件有效\n\(metadata.appName)\n\(metadata.version)\n\(metadata.bundleIdentifier)"
        } else {
            recheckMessage = "无法读取 IPA 信息，请检查文件是否完整。"
        }
        Task { await refreshFiles() }
    }

    private func performDeleteOriginal(_ url: URL) {
        let standardizedPath = url.standardizedFileURL.path
        let metadata = IPAMetadata.read(at: url)
        let manager = UnifiedDownloadManager.shared

        if let job = decryptJob(for: url) {
            decryptStore.remove(job)
        }
        try? FileManager.default.removeItem(at: url)

        // If this IPA came from an App Store download, also remove its
        // completed download record and the record's cached island icon.
        let relatedDownloads = manager.downloadRequests.filter { request in
            guard !request.package.isTestFlight,
                  request.runtime.status == .completed else { return false }
            if request.localFilePath.map({ URL(fileURLWithPath: $0).standardizedFileURL.path }) == standardizedPath {
                return true
            }
            guard let metadata,
                  !metadata.bundleIdentifier.isEmpty,
                  request.bundleIdentifier == metadata.bundleIdentifier,
                  request.version == metadata.version else { return false }
            return true
        }

        for request in relatedDownloads {
            if let localPath = request.localFilePath {
                try? FileManager.default.removeItem(atPath: localPath)
            }
            manager.deleteDownload(request: request)
        }
        if !relatedDownloads.isEmpty {
            manager.saveDownloadTasks()
        }

        Task { await refreshFiles() }
    }

    @MainActor
    private func refreshFiles() async {
        decryptStore.reload()
        let inbox = decryptStore.inboxURL
        let downloads = documentsURL.appendingPathComponent("Downloads", isDirectory: true)
        // Prefer the real downloaded/document source. DecryptInbox contains
        // working copies; deduplicate them against the original by IPA identity.
        let roots = [downloads, documentsURL, inbox]

        let folder = DecryptedFilesView.folderURL
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        let artifacts = DecryptArtifactIndex.load(in: folder)
        let artifactMap = Dictionary(artifacts.map { ($0.outputName, $0) }) { first, _ in first }

        var seenPaths = Set<String>()
        var seenPackages = Set<String>()
        var originals: [URL] = []
        for root in roots {
            let rootURLs = (try? FileManager.default.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
                options: [.skipsHiddenFiles]
            )) ?? []
            for url in rootURLs where url.pathExtension.lowercased() == "ipa" {
                let path = url.standardizedFileURL.path
                guard seenPaths.insert(path).inserted else { continue }
                let metadata = IPAMetadata.read(at: url)
                let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                let identity: String? = {
                    guard let metadata, !metadata.bundleIdentifier.isEmpty else { return nil }
                    return "\(metadata.bundleIdentifier)|\(metadata.version)|\(size)"
                }()
                if let identity, !seenPackages.insert(identity).inserted { continue }
                originals.append(url)
            }
        }
        originalFiles = originals.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        decryptedFiles = urls.filter { $0.pathExtension.lowercased() == "ipa" }.map { url in
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            return DecryptedFileItem(
                url: url,
                size: Int64(values?.fileSize ?? 0),
                modified: values?.contentModificationDate ?? .distantPast,
                artifact: artifactMap[url.lastPathComponent]
            )
        }.sorted { $0.modified > $1.modified }
    }
}


private struct PackageDetailDestination: Identifiable, Hashable {
    let id = UUID()
    let url: URL
    let appName: String
    let isDecrypted: Bool
    var isSigned: Bool = false
}

private struct PackageDecryptConsoleSheet: View {
    @ObservedObject var job: DecryptJob
    let accentColor: Color
    let onCancel: () -> Void
    let onShare: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                DecryptConsoleView(
                    log: job.log,
                    outcome: job.state.consoleOutcome,
                    appName: job.displayName,
                    bundleIdentifier: job.metadata.bundleIdentifier,
                    message: job.message,
                    decryptedURL: job.outputURL,
                    accentColor: accentColor,
                    onCancel: onCancel,
                    onShare: onShare
                )
                .padding(14)
            }
            .navigationTitle("脱壳控制台")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}

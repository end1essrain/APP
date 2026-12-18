import SwiftUI
import UniformTypeIdentifiers
import UIKit
import ZIPFoundation
import Observation

/// A private, local file workspace. All operations stay inside the app sandbox
/// unless the user explicitly imports or shares a document.
struct FilesView: View {
    @Environment(ThemeManager.self) private var themeManager
    @EnvironmentObject private var tabBarStyleManager: TabBarStyleManager
    @State private var transferState = FilesTransferState()
    @State private var navigationPath: [URL] = []
    private static var workspace: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Files", isDirectory: true)
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            FilesDirectoryView(
                directory: Self.workspace,
                transferState: transferState,
                isRoot: true,
                onOpenDirectory: { navigationPath.append($0) }
            )
            .environment(themeManager)
            .navigationDestination(for: URL.self) { directory in
                FilesDirectoryView(
                    directory: directory,
                    transferState: transferState,
                    onOpenDirectory: { navigationPath.append($0) }
                )
                .environment(themeManager)
            }
        }
    }
}

private struct FilesDirectoryView: View {
    @Environment(ThemeManager.self) private var themeManager
    @EnvironmentObject private var tabBarStyleManager: TabBarStyleManager
    let directory: URL
    let transferState: FilesTransferState
    var isRoot = false
    let onOpenDirectory: (URL) -> Void

    @State private var items: [URL] = []
    @State private var searchText = ""
    @State private var sortMode = FileSortMode.name
    @State private var showsHiddenFiles = false
    @State private var showImporter = false
    @State private var creation: FileCreation?
    @State private var renameTarget: URL?
    @State private var renameName = ""
    @State private var deleteTarget: URL?
    @State private var actionTarget: URL?
    @State private var selectionMode = false
    @State private var selectedPaths: Set<String> = []
    @State private var message: String?
    @State private var pendingTransferSources: [URL] = []
    @State private var transferConflict: URL?
    @State private var showTransferConflict = false

    private var isActionBarActive: Bool {
        selectionMode || !transferState.urls.isEmpty
    }

    private var filteredItems: [URL] {
        let filtered = items.filter { url in
            let name = url.lastPathComponent
            let matchesSearch = searchText.isEmpty || name.localizedCaseInsensitiveContains(searchText)
            let isHidden = name.hasPrefix(".")
            return matchesSearch && (showsHiddenFiles || !isHidden)
        }
        return filtered.sorted { lhs, rhs in
            let lhsDirectory = isDirectory(lhs)
            let rhsDirectory = isDirectory(rhs)
            if lhsDirectory != rhsDirectory { return lhsDirectory }
            switch sortMode {
            case .name:
                return lhs.lastPathComponent.localizedStandardCompare(rhs.lastPathComponent) == .orderedAscending
            case .date:
                let left = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let right = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return left > right
            case .size:
                let left = (try? lhs.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                let right = (try? rhs.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                return left > right
            }
        }
    }

    var body: some View {
        ZStack {
            LiquidGlassBackdrop()
                .environment(themeManager)
                .ignoresSafeArea()

            List {
                Section {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(themeManager.textSecondary)
                        TextField("搜索文件", text: $searchText)
                            .font(.app(size: 15))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(themeManager.textSecondary.opacity(0.10), in: Capsule())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0))
                }

                if filteredItems.isEmpty {
                    Section {
                        VStack(spacing: 10) {
                            Image(systemName: "folder")
                                .font(.system(size: 38, weight: .regular))
                                .foregroundStyle(themeManager.textSecondary.opacity(0.65))
                            Text(searchText.isEmpty ? "文件夹为空" : "没有找到文件")
                                .font(.app(size: 16, weight: .semibold))
                                .foregroundStyle(themeManager.textPrimary)
                            Text(searchText.isEmpty ? "点击右上角 ＋ 导入文件，或新建文件和文件夹。" : "尝试其他文件名。")
                                .font(.app(size: 12))
                                .foregroundStyle(themeManager.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 42)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                } else {
                    Section {
                        ForEach(filteredItems, id: \.path) { url in
                            fileRow(url)
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        }
                    } header: {
                        Text("\(filteredItems.count) 个项目")
                            .font(.app(size: 12))
                            .foregroundStyle(themeManager.textSecondary)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.clear)
        }
        .navigationTitle(isRoot ? "文件" : directory.lastPathComponent)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("导入文件", systemImage: "square.and.arrow.down") { showImporter = true }
                    Divider()
                    Button("新建文件夹", systemImage: "folder.badge.plus") { creation = .folder }
                    Button("新建空文件", systemImage: "doc.badge.plus") { creation = .file }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .semibold))
                }
                .accessibilityLabel("新建或导入")
            }
            if selectionMode {
                ToolbarItem(placement: .topBarLeading) {
                    Button("全选") { selectedPaths = Set(filteredItems.map(\.path)) }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { selectionMode = false; selectedPaths.removeAll() }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("排序", selection: $sortMode) {
                        ForEach(FileSortMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    Toggle("显示隐藏文件", isOn: $showsHiddenFiles)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 18, weight: .semibold))
                }
                .accessibilityLabel("更多文件选项")
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if selectionMode {
                selectionActionBar
            } else if !transferState.urls.isEmpty {
                transferActionBar
            }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            importFiles(result)
        }
        .sheet(item: $creation) { mode in
            FileCreateSheet(mode: mode) { name, text in
                createItem(name: name, text: text, mode: mode)
            }
            .environment(themeManager)
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
        }
        .alert("重命名", isPresented: Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )) {
            TextField("名称", text: $renameName)
            Button("取消", role: .cancel) { renameTarget = nil }
            Button("保存") { renameItem() }
        }
        .confirmationDialog(
            "文件操作",
            isPresented: Binding(get: { actionTarget != nil }, set: { if !$0 { actionTarget = nil } }),
            titleVisibility: .visible
        ) {
            if let url = actionTarget {
                if url.pathExtension.lowercased() == "ipa" {
                    Button("签名", systemImage: "signature") { sendToSigning(url) }
                    Button("安装", systemImage: "arrow.down.app") { installIPA(url) }
                    Button("解压", systemImage: "archivebox") { extractArchive(url) }
                } else if url.pathExtension.lowercased() == "zip" {
                    Button("解压", systemImage: "archivebox") { extractArchive(url) }
                }
            }
            Button("取消", role: .cancel) { actionTarget = nil }
        } message: {
            Text(actionTarget?.lastPathComponent ?? "")
        }
        .confirmationDialog(
            "删除此项目？",
            isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } }),
            titleVisibility: .visible
        ) {
            Button("删除", role: .destructive) { deleteItem() }
            Button("取消", role: .cancel) { deleteTarget = nil }
        } message: {
            Text(deleteTarget?.lastPathComponent ?? "")
        }
        .alert("文件操作", isPresented: Binding(
            get: { message != nil },
            set: { if !$0 { message = nil } }
        )) {
            Button("好", role: .cancel) { message = nil }
        } message: {
            Text(message ?? "")
        }
        .confirmationDialog(
            "目标文件夹中已存在同名项目",
            isPresented: $showTransferConflict,
            titleVisibility: .visible
        ) {
            Button("覆盖") { resolveTransferConflict(.overwrite) }
            Button("重命名后粘贴") { resolveTransferConflict(.rename) }
            Button("取消", role: .cancel) { resolveTransferConflict(.cancel) }
        } message: {
            Text(transferConflict?.lastPathComponent ?? "")
        }

        .toolbar(isActionBarActive ? .hidden : .visible, for: .tabBar)
        .onChange(of: isActionBarActive) { _, isActive in
            tabBarStyleManager.isFileTransferActive = isActive
        }
        .onAppear {
            refresh()
            tabBarStyleManager.isFileTransferActive = isActionBarActive
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            refresh()
        }
    }

    @ViewBuilder
    private func fileRow(_ url: URL) -> some View {
        let folder = isDirectory(url)
        let size = fileSize(url)
        Group {
            if selectionMode {
                Button { toggleSelection(url) } label: {
                    rowLabel(url, folder: folder, size: size)
                }
                .buttonStyle(.plain)
            } else if folder {
                Button {
                    onOpenDirectory(url)
                } label: {
                    rowLabel(url, folder: true, size: size)
                }
                .buttonStyle(.plain)
            } else {
                Button { actionTarget = url } label: {
                    rowLabel(url, folder: false, size: size)
                }
                .buttonStyle(.plain)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) { deleteTarget = url } label: {
                Label("删除", systemImage: "trash")
            }
            .tint(.red)
        }
        .contextMenu {
            if !folder {
                ShareLink(item: url) { Label("分享", systemImage: "square.and.arrow.up") }
            }
            Button("选择", systemImage: "checkmark.circle") {
                selectionMode = true
                selectedPaths.insert(url.path)
            }
            Button("复制", systemImage: "doc.on.doc") { beginTransfer([url], mode: .copy) }
            Button("移动", systemImage: "folder") { beginTransfer([url], mode: .move) }
            Button("压缩", systemImage: "archivebox") { createArchive(for: [url], archiveName: url.lastPathComponent + ".zip") }
            Button("重命名", systemImage: "pencil") {
                renameTarget = url
                renameName = url.lastPathComponent
            }
            Button("删除", systemImage: "trash", role: .destructive) { deleteTarget = url }
            Button("取消", systemImage: "xmark", role: .cancel) { }
        }
    }

    private func rowLabel(_ url: URL, folder: Bool, size: String) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(themeManager.accentColor.opacity(0.12))
                    .frame(width: 44, height: 44)
                Image(systemName: folder ? "folder.fill" : fileSymbol(url))
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(themeManager.accentForeground)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(url.lastPathComponent)
                    .font(.app(size: 15, weight: .medium))
                    .foregroundStyle(themeManager.textPrimary)
                    .lineLimit(1)
                Text(folder ? "文件夹" : size)
                    .font(.app(size: 12))
                    .foregroundStyle(themeManager.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if selectionMode {
                Image(systemName: selectedPaths.contains(url.path) ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(selectedPaths.contains(url.path) ? themeManager.accentColor : themeManager.textSecondary)
            }
        }
        .padding(10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func toggleSelection(_ url: URL) {
        if selectedPaths.contains(url.path) { selectedPaths.remove(url.path) }
        else { selectedPaths.insert(url.path) }
    }

    private var selectionActionBar: some View {
        HStack(spacing: 0) {
            actionBarButton("复制", systemImage: "doc.on.doc") {
                beginTransferForSelection(mode: .copy)
            }
            actionBarButton("移动", systemImage: "folder") {
                beginTransferForSelection(mode: .move)
            }
            actionBarButton("压缩", systemImage: "archivebox") {
                let selected = filteredItems.filter { selectedPaths.contains($0.path) }
                guard !selected.isEmpty else { return }
                createArchive(for: selected, archiveName: "压缩文件.zip")
                selectionMode = false
                selectedPaths.removeAll()
            }
            actionBarButton("删除", systemImage: "trash", tint: .red) {
                deleteSelectedItems()
            }
            actionBarButton("取消", systemImage: "xmark") {
                selectionMode = false
                selectedPaths.removeAll()
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
        .background(.regularMaterial)
    }

    private var transferActionBar: some View {
        HStack(spacing: 12) {
            Text(transferState.mode == .copy ? "已复制 \(transferState.urls.count) 项" : "已选择移动 \(transferState.urls.count) 项")
                .font(.app(size: 13, weight: .medium))
                .lineLimit(1)
            Spacer(minLength: 4)
            Button("取消") { transferState.urls.removeAll() }
                .font(.app(size: 14, weight: .medium))
            Button("粘贴") { performTransfer() }
                .font(.app(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 9)
                .background(themeManager.accentColor, in: Capsule())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial)
    }

    private func actionBarButton(
        _ title: String,
        systemImage: String,
        tint: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: systemImage).font(.system(size: 17, weight: .medium))
                Text(title).font(.app(size: 10, weight: .medium))
            }
            .foregroundStyle(tint ?? themeManager.textPrimary)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func beginTransfer(_ urls: [URL], mode: FileTransferMode) {
        transferState.urls = urls
        transferState.mode = mode
    }

    private func beginTransferForSelection(mode: FileTransferMode) {
        let selected = filteredItems.filter { selectedPaths.contains($0.path) }
        guard !selected.isEmpty else { return }
        beginTransfer(selected, mode: mode)
        selectionMode = false
        selectedPaths.removeAll()
    }

    private enum TransferConflictChoice {
        case overwrite
        case rename
        case cancel
    }

    private func performTransfer() {
        guard !transferState.urls.isEmpty else { return }
        pendingTransferSources = transferState.urls
        processNextTransfer()
    }

    private func processNextTransfer() {
        while let source = pendingTransferSources.first {
            let destination = directory.appendingPathComponent(source.lastPathComponent)
            if source.standardizedFileURL == destination.standardizedFileURL {
                pendingTransferSources.removeFirst()
                transferState.urls = pendingTransferSources
                continue
            }
            if FileManager.default.fileExists(atPath: destination.path) {
                transferConflict = source
                showTransferConflict = true
                return
            }
            do {
                try transferItem(source, to: destination)
                pendingTransferSources.removeFirst()
                transferState.urls = pendingTransferSources
            } catch {
                pendingTransferSources.removeAll()
                transferState.urls.removeAll()
                message = "操作失败：\(error.localizedDescription)"
                refresh()
                return
            }
        }

        transferState.urls.removeAll()
        refresh()
        message = transferState.mode == .copy ? "复制完成。" : "移动完成。"
    }

    private func resolveTransferConflict(_ choice: TransferConflictChoice) {
        guard let source = transferConflict else { return }
        transferConflict = nil
        showTransferConflict = false

        switch choice {
        case .cancel:
            pendingTransferSources.removeAll()
            transferState.urls.removeAll()
            message = "已取消剩余传输。"
            refresh()
            return
        case .overwrite:
            let destination = directory.appendingPathComponent(source.lastPathComponent)
            do {
                if FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.removeItem(at: destination)
                }
                try transferItem(source, to: destination)
                pendingTransferSources.removeFirst()
                transferState.urls = pendingTransferSources
                processNextTransfer()
            } catch {
                pendingTransferSources.removeAll()
                message = "操作失败：\(error.localizedDescription)"
                refresh()
            }
        case .rename:
            let destination = uniqueURL(for: source.lastPathComponent)
            do {
                try transferItem(source, to: destination)
                pendingTransferSources.removeFirst()
                transferState.urls = pendingTransferSources
                processNextTransfer()
            } catch {
                pendingTransferSources.removeAll()
                message = "操作失败：\(error.localizedDescription)"
                refresh()
            }
        }
    }

    private func transferItem(_ source: URL, to destination: URL) throws {
        if transferState.mode == .copy {
            try FileManager.default.copyItem(at: source, to: destination)
        } else {
            try FileManager.default.moveItem(at: source, to: destination)
        }
    }

    private func deleteSelectedItems() {
        let targets = items.filter { selectedPaths.contains($0.path) }
        do {
            for url in targets { try FileManager.default.removeItem(at: url) }
            selectedPaths.removeAll()
            selectionMode = false
            refresh()
        } catch {
            message = "删除失败：\(error.localizedDescription)"
        }
    }

    private func sendToSigning(_ url: URL) {
        actionTarget = nil
        Task {
            do {
                let imported = try await SigningStore.shared.importIPABackground(from: url)
                await MainActor.run {
                    SigningHandoff.shared.pendingIPA = imported
                    TabRouter.shared.requested = .sign
                }
            } catch {
                await MainActor.run { message = "导入签名失败：\(error.localizedDescription)" }
            }
        }
    }

    private func installIPA(_ url: URL) {
        actionTarget = nil
        Task {
            do {
                try await SigningInstaller.install(ipaURL: url)
                await MainActor.run { message = "已提交安装请求。" }
            } catch {
                await MainActor.run { message = "安装失败：\(error.localizedDescription)" }
            }
        }
    }

    private func fileSymbol(_ url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "zip", "ipa": return "doc.zipper"
        case "pdf": return "doc.richtext"
        case "jpg", "jpeg", "png", "heic", "gif": return "photo"
        case "mp4", "mov", "m4v": return "video"
        case "mp3", "m4a", "wav": return "waveform"
        case "txt", "md", "rtf": return "doc.text"
        case "json", "plist", "xml": return "curlybraces"
        default: return "doc"
        }
    }

    private func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
    }

    private func fileSize(_ url: URL) -> String {
        if isDirectory(url) { return "文件夹" }
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    private func refresh() {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            items = try FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey],
                options: [.skipsPackageDescendants]
            )
        } catch {
            message = "读取文件失败：\(error.localizedDescription)"
        }
    }

    private func uniqueURL(for name: String) -> URL {
        var candidate = directory.appendingPathComponent(name)
        var index = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            let base = candidate.deletingPathExtension().lastPathComponent
            let ext = candidate.pathExtension
            let next = ext.isEmpty ? "\(base) \(index)" : "\(base) \(index).\(ext)"
            candidate = directory.appendingPathComponent(next)
            index += 1
        }
        return candidate
    }

    private func importFiles(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            message = "导入失败：\(error.localizedDescription)"
        case .success(let urls):
            var failures: [String] = []
            for source in urls {
                let accessed = source.startAccessingSecurityScopedResource()
                defer { if accessed { source.stopAccessingSecurityScopedResource() } }
                do {
                    let destination = uniqueURL(for: source.lastPathComponent)
                    try FileManager.default.copyItem(at: source, to: destination)
                } catch {
                    failures.append("\(source.lastPathComponent)：\(error.localizedDescription)")
                }
            }
            refresh()
            if !failures.isEmpty { message = failures.joined(separator: "\n") }
        }
    }

    private func createItem(name rawName: String, text: String, mode: FileCreation) {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !name.contains("/"), !name.contains("\\") else {
            message = "请输入有效名称。"
            return
        }
        let url = uniqueURL(for: name)
        do {
            switch mode {
            case .folder:
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
            case .file:
                try Data(text.utf8).write(to: url, options: .atomic)
            }
            refresh()
        } catch {
            message = "新建失败：\(error.localizedDescription)"
        }
    }

    private func renameItem() {
        guard let source = renameTarget else { return }
        let name = renameName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !name.contains("/"), !name.contains("\\") else {
            message = "请输入有效名称。"
            return
        }
        let destination = directory.appendingPathComponent(name)
        guard !FileManager.default.fileExists(atPath: destination.path) else {
            message = "同名文件或文件夹已存在。"
            return
        }
        do {
            try FileManager.default.moveItem(at: source, to: destination)
            renameTarget = nil
            refresh()
        } catch {
            message = "重命名失败：\(error.localizedDescription)"
        }
    }

    private func deleteItem() {
        guard let url = deleteTarget else { return }
        do {
            try FileManager.default.removeItem(at: url)
            deleteTarget = nil
            refresh()
        } catch {
            message = "删除失败：\(error.localizedDescription)"
        }
    }

    private func createArchive(for sources: [URL], archiveName: String) {
        guard !sources.isEmpty else { return }
        let output = uniqueURL(for: archiveName)
        do {
            let archive = try Archive(url: output, accessMode: .create)
            let fm = FileManager.default
            var addedEntries = 0

            for source in sources {
                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: source.path, isDirectory: &isDir) else {
                    throw CocoaError(.fileNoSuchFile)
                }

                var files: [URL] = []
                if isDir.boolValue {
                    if let enumerator = fm.enumerator(
                        at: source,
                        includingPropertiesForKeys: [.isDirectoryKey],
                        options: [.skipsHiddenFiles]
                    ) {
                        for case let child as URL in enumerator where !isDirectory(child) {
                            files.append(child)
                        }
                    }
                } else {
                    files = [source]
                }

                for file in files {
                    let relativePath: String
                    if sources.count == 1 {
                        relativePath = String(file.path.dropFirst(source.deletingLastPathComponent().path.count + 1))
                    } else if isDir.boolValue {
                        let innerPath = String(file.path.dropFirst(source.path.count + 1))
                        relativePath = source.lastPathComponent + "/" + innerPath
                    } else {
                        relativePath = source.lastPathComponent
                    }
                    try archive.addEntry(with: relativePath, fileURL: file, compressionMethod: .deflate)
                    addedEntries += 1
                }
            }

            guard addedEntries > 0 else {
                try? fm.removeItem(at: output)
                message = "所选项目为空，没有可压缩的文件。"
                return
            }
            refresh()
            message = "压缩完成：\(output.lastPathComponent)"
        } catch {
            try? FileManager.default.removeItem(at: output)
            message = "压缩失败：\(error.localizedDescription)"
        }
    }

    private func extractArchive(_ source: URL) {
        let folderName = source.deletingPathExtension().lastPathComponent
        let destination = uniqueURL(for: folderName)
        do {
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)
            let archive = try Archive(url: source, accessMode: .read)
            for entry in archive {
                let path = entry.path
                let components = path.split(separator: "/")
                guard !path.hasPrefix("/"), !components.contains(".."), !components.contains(".") else {
                    throw Archive.ArchiveError.invalidEntryPath
                }
                let target = components.reduce(destination) { $0.appendingPathComponent(String($1)) }
                if entry.type == .directory {
                    try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
                } else if entry.type == .file {
                    try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try archive.extract(entry, to: target)
                }
            }
            refresh()
            message = "解压完成：\(destination.lastPathComponent)"
        } catch {
            try? FileManager.default.removeItem(at: destination)
            message = "解压失败：\(error.localizedDescription)"
        }
    }
}

private enum FileSortMode: String, CaseIterable, Identifiable {
    case name
    case date
    case size

    var id: String { rawValue }
    var title: String {
        switch self {
        case .name: return "名称"
        case .date: return "修改日期"
        case .size: return "大小"
        }
    }
}

@Observable
private final class FilesTransferState {
    var urls: [URL] = []
    var mode: FileTransferMode = .copy
}

private enum FileTransferMode {
    case copy
    case move
}

private enum FileCreation: String, Identifiable {
    case folder
    case file
    var id: String { rawValue }
    var title: String { self == .folder ? "新建文件夹" : "新建空文件" }
}

private struct FileCreateSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ThemeManager.self) private var themeManager
    let mode: FileCreation
    let onCreate: (String, String) -> Void
    @State private var name = ""
    @State private var contents = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField(mode == .folder ? "文件夹名称" : "文件名称（可包含扩展名）", text: $name)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if mode == .file {
                    Section("文件内容") {
                        TextEditor(text: $contents)
                            .frame(minHeight: 120)
                    }
                }
            }
            .navigationTitle(mode.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("创建") {
                        onCreate(name, contents)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .tint(themeManager.accentColor)
        }
    }
}

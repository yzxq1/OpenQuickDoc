import SwiftUI
import AppKit

struct ContentView: View {
    @State private var settings = AppSettings.load()
    @State private var newExt = ""
    @State private var extNotice: String?
    @State private var showResetConfirm = false
    @State private var appRefreshToken = UUID()

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.1.0"
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            HSplitView {
                typeList.frame(minWidth: 310, idealWidth: 340)
                options.frame(minWidth: 360)
            }
        }
        .frame(minWidth: 700, minHeight: 540)
        // 任一设置变化即保存，替代每个控件各写一个 onChange
        .onChange(of: settings) { newValue in newValue.save() }
        .onChange(of: newExt) { _ in
            if extNotice != nil { extNotice = nil }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            appRefreshToken = UUID()
        }
        .alert("恢复默认设置？", isPresented: $showResetConfirm) {
            Button("取消", role: .cancel) {}
            Button("恢复默认", role: .destructive) {
                settings = .defaults
                extNotice = nil
            }
        } message: {
            Text("这将重置文件类型勾选、排序、编辑器选项以及所有自定义后缀。")
        }
    }

    // MARK: 顶栏

    private var header: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 46, height: 46)
                .shadow(color: .black.opacity(0.18), radius: 4, y: 2)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text("OpenQuickDoc")
                        .font(.title3.weight(.semibold))
                    Text("v\(appVersion)")
                        .font(.caption2.weight(.medium))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.secondary.opacity(0.14)))
                }
                Text("Finder 右键新建文件 · IDE / 终端直达 · 拷贝路径")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            HStack(spacing: 8) {
                Button { openExtensionSettings() } label: {
                    Label("扩展设置", systemImage: "puzzlepiece.extension")
                }
                Button { restartFinder() } label: {
                    Label("重启访达", systemImage: "arrow.clockwise")
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    // MARK: 文件类型

    private var typeList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("右键新建的文件类型")
                    .font(.subheadline.weight(.semibold))
                Text("\(settings.enabledTypes.count)/\(FileItemDefinition.all.count)")
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.secondary.opacity(0.12)))
                Spacer()
                Label("拖动排序", systemImage: "line.3.horizontal")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)

            List {
                ForEach(settings.menuOrder, id: \.self) { id in
                    if let def = FileItemDefinition.find(id) {
                        HStack(spacing: 10) {
                            Toggle("", isOn: enabledBinding(id))
                                .labelsHidden()
                            symbolBadge(def.symbol, tint: tintColor(for: def.id))
                            Text(def.name)
                                .font(.body)
                            Spacer()
                        }
                        .padding(.vertical, 3)
                    }
                }
                .onMove { from, to in settings.menuOrder.move(fromOffsets: from, toOffset: to) }
            }
            .listStyle(.inset)
        }
    }

    private func enabledBinding(_ id: String) -> Binding<Bool> {
        Binding(
            get: { settings.enabledTypes.contains(id) },
            set: { on in
                settings.enabledTypes.removeAll { $0 == id }
                if on { settings.enabledTypes.append(id) }
            }
        )
    }

    // MARK: 选项

    private var options: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                GroupBox(label: sectionLabel("菜单样式", systemImage: "list.bullet.indent", tint: .blue)) {
                    VStack(alignment: .leading, spacing: 9) {
                        Toggle("收纳为二级菜单（新建文件 ›）", isOn: $settings.useSubmenu)
                        Toggle("新建后直接打开文件（否则在访达中选中）", isOn: $settings.openFileAfterCreation)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                }

                GroupBox(label: sectionLabel("在编辑器中打开", systemImage: "chevron.left.forwardslash.chevron.right", tint: .indigo)) {
                    VStack(alignment: .leading, spacing: 9) {
                        editorToggle(isOn: $settings.openInAntigravityEnabled, editor: .antigravity)
                        editorToggle(isOn: $settings.openInVSCodeEnabled, editor: .vscode)
                        editorToggle(isOn: $settings.openInPyCharmEnabled, editor: .pycharm)
                        Text("右键文件夹 → 打开该文件夹；空白处右键 → 打开当前目录。")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(.top, 2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                }
                .id(appRefreshToken)

                GroupBox(label: sectionLabel("快捷操作", systemImage: "sparkles", tint: .orange)) {
                    VStack(alignment: .leading, spacing: 9) {
                        Toggle("拷贝路径（多选时每行一个）", isOn: $settings.pathCopyEnabled)
                        Toggle("终端直达", isOn: $settings.terminalDirectEnabled)
                        if settings.terminalDirectEnabled {
                            HStack(spacing: 8) {
                                appBadge(bundleIDs: [settings.selectedTerminal.bundleIdentifier],
                                         fallbackSymbol: "terminal", tint: .teal)
                                Picker("终端：", selection: $settings.selectedTerminal) {
                                    ForEach(TerminalType.allCases) { t in
                                        Text(t.rawValue + (isInstalled([t.bundleIdentifier]) ? "" : "（未安装）")).tag(t)
                                    }
                                }
                                .frame(maxWidth: 260)
                            }
                            .padding(.leading, 18)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                }

                GroupBox(label: sectionLabel("自定义后缀", systemImage: "plus.square.on.square", tint: .purple)) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            TextField("例如 .yaml 或 toml", text: $newExt)
                                .textFieldStyle(.roundedBorder)
                                .onSubmit(addExtension)
                            Button("添加", action: addExtension)
                                .disabled(FileItemDefinition.sanitizeExtension(newExt) == nil)
                        }
                        if let extNotice {
                            Text(extNotice)
                                .font(.caption)
                                .foregroundColor(.orange)
                        }
                        ForEach(settings.customExtensions, id: \.self) { ext in
                            HStack(spacing: 8) {
                                symbolBadge("doc.badge.plus", tint: .purple, size: 22)
                                Text("新建 \(ext.uppercased()) 文件")
                                    .font(.callout)
                                Text(".\(ext)")
                                    .font(.caption.monospaced())
                                    .foregroundColor(.secondary)
                                Spacer()
                                Button { settings.customExtensions.removeAll { $0 == ext } } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .foregroundColor(.red.opacity(0.85))
                                }
                                .buttonStyle(.borderless)
                                .help("移除 .\(ext)")
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                }

                GroupBox(label: sectionLabel("自定义模板", systemImage: "folder.badge.gearshape", tint: .teal)) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("在模板目录放入 template.md、template.docx 等，新建时优先使用。")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Button {
                            SharedPaths.ensureDirectories()
                            NSWorkspace.shared.open(SharedPaths.templates)
                        } label: {
                            Label("打开模板文件夹", systemImage: "folder")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                }

                HStack {
                    Spacer()
                    Button("恢复默认设置") { showResetConfirm = true }
                }
            }
            .padding(16)
        }
    }

    // MARK: 视觉组件

    private func sectionLabel(_ title: String, systemImage: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.caption.weight(.semibold))
                .foregroundColor(tint)
            Text(title)
                .font(.subheadline.weight(.medium))
        }
    }

    private func symbolBadge(_ name: String, tint: Color, size: CGFloat = 24) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(tint.opacity(0.15))
                .frame(width: size, height: size)
            Image(systemName: name)
                .font(.system(size: size * 0.52, weight: .semibold))
                .foregroundColor(tint)
        }
    }

    private func appBadge(bundleIDs: [String], fallbackSymbol: String, tint: Color) -> some View {
        Group {
            if let icon = installedAppIcon(bundleIDs) {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 20, height: 20)
            } else {
                symbolBadge(fallbackSymbol, tint: tint, size: 20)
            }
        }
    }

    private func editorToggle(isOn: Binding<Bool>, editor: EditorTarget) -> some View {
        let installed = isInstalled(editor.bundleIdentifiers)
        return HStack(spacing: 8) {
            Toggle(isOn: isOn) {
                HStack(spacing: 8) {
                    appBadge(bundleIDs: editor.bundleIdentifiers,
                             fallbackSymbol: editor.fallbackSymbol,
                             tint: editorTint(editor))
                    Text(editor.title)
                }
            }
            Spacer()
            Text(installed ? "已安装" : "未安装")
                .font(.caption2.weight(.medium))
                .foregroundColor(installed ? .green : .orange)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill((installed ? Color.green : Color.orange).opacity(0.14)))
        }
    }

    private func editorTint(_ editor: EditorTarget) -> Color {
        switch editor {
        case .antigravity: return .indigo
        case .vscode:      return .blue
        case .pycharm:     return .green
        }
    }

    private func tintColor(for id: String) -> Color {
        switch id {
        case "txt":   return .secondary
        case "md":    return .indigo
        case "docx":  return .blue
        case "xlsx":  return .green
        case "csv":   return .mint
        case "pptx":  return .orange
        case "json":  return .yellow
        case "blank": return .gray
        case "py":    return .cyan
        case "html":  return .red
        case "sh":    return .teal
        case "rtf":   return .purple
        default:      return .accentColor
        }
    }

    // MARK: 交互

    private func addExtension() {
        guard let ext = FileItemDefinition.sanitizeExtension(newExt) else { return }
        if FileItemDefinition.all.contains(where: { $0.ext == ext }) {
            extNotice = ".\(ext) 已在左侧内置文件类型中，直接勾选即可。"
            return
        }
        if settings.customExtensions.contains(ext) {
            extNotice = ".\(ext) 已经添加过了。"
            return
        }
        settings.customExtensions.append(ext)
        settings.normalize()
        newExt = ""
        extNotice = nil
    }

    // MARK: 工具

    private func installedAppURL(_ ids: [String]) -> URL? {
        ids.lazy.compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }.first
    }

    private func installedAppIcon(_ ids: [String]) -> NSImage? {
        guard let url = installedAppURL(ids) else { return nil }
        let img = NSWorkspace.shared.icon(forFile: url.path)
        img.size = NSSize(width: 20, height: 20)
        return img
    }

    private func isInstalled(_ ids: [String]) -> Bool {
        installedAppURL(ids) != nil
    }

    private func openExtensionSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences") {
            NSWorkspace.shared.open(url)
        }
    }

    private func restartFinder() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        task.arguments = ["Finder"]
        try? task.run()
    }
}

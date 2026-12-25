import SwiftUI
import PhotosUI

struct ChatView: View {
    @StateObject private var store = RemoteStore()
    @State private var showDrawer = false
    @State private var showSettings = false
    @State private var optionSheetType: String?
    @State private var optionItems: [OptionItem] = []
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var copiedId: String?
    @State private var showQuota = false
    @State private var quotaText = ""

    @FocusState private var inputFocused: Bool

    var colorScheme: ColorScheme? {
        if store.themeMode == "light" { return .light }
        if store.themeMode == "dark" { return .dark }
        return nil
    }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                topBar
                subBar
                messageList
                actionBar
                composerBar
            }
            .background(Color(.systemGroupedBackground))
            .gesture(
                DragGesture(minimumDistance: 35, coordinateSpace: .local)
                    .onEnded { val in
                        if val.translation.width > 70 && abs(val.translation.height) < 50 {
                            withAnimation(.easeOut(duration: 0.22)) { showDrawer = true }
                        }
                    }
            )

            if showDrawer {
                drawerOverlay
            }
        }
        .preferredColorScheme(colorScheme)
        .onAppear { store.startPolling() }
        .onDisappear { store.stopPolling() }
        .sheet(isPresented: $showSettings) { settingsSheet }
        .sheet(isPresented: $showQuota) { quotaSheet }
        .sheet(item: Binding(
            get: { optionSheetType.map { OptionSheetWrapper(type: $0) } },
            set: { optionSheetType = $0?.type }
        )) { wrapper in
            optionSheet(type: wrapper.type)
        }
        .onChange(of: pickerItems) { newItems in
            Task {
                for item in newItems {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let uiImg = UIImage(data: data),
                       let jpeg = uiImg.jpegData(compressionQuality: 0.82) {
                        store.pendingImages.append(SelectedImageItem(data: jpeg, image: uiImg))
                    }
                }
                pickerItems = []
            }
        }
    }

    // MARK: - 顶部栏
    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                withAnimation(.easeOut(duration: 0.22)) { showDrawer = true }
            } label: {
                Image(systemName: "line.3.horizontal.decrease")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundColor(.primary)
                    .frame(width: 36, height: 36)
            }

            Text(store.title)
                .font(.system(size: 16, weight: .semibold))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                Task { await store.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                    .frame(width: 34, height: 34)
            }

            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(.primary)
                    .frame(width: 34, height: 34)
            }

            Circle()
                .fill(store.connected ? Color.green : Color.red)
                .frame(width: 9, height: 9)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(.systemBackground))
    }

    // MARK: - 模型与权限栏
    private var subBar: some View {
        HStack(spacing: 8) {
            Button {
                optionItems = []
                optionSheetType = "model"
                Task { optionItems = await store.fetchOptions(type: "model") }
            } label: {
                Text("\(store.model) ▾")
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color(.secondarySystemBackground))
                    .foregroundColor(.primary)
                    .cornerRadius(8)
            }

            Button {
                optionItems = []
                optionSheetType = "mode"
                Task { optionItems = await store.fetchOptions(type: "mode") }
            } label: {
                Text("\(store.mode) ▾")
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color(.secondarySystemBackground))
                    .foregroundColor(.primary)
                    .cornerRadius(8)
            }

            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
        .background(Color(.systemBackground))
        .overlay(Divider(), alignment: .bottom)
    }

    // MARK: - 消息列表
    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 14) {
                    if store.messages.isEmpty {
                        VStack(spacing: 8) {
                            Text(store.connected ? "当前未打开对话，右滑或点左上角菜单切换" : "正在连接电脑端 Antigravity...")
                                .font(.system(size: 14))
                                .foregroundColor(.secondary)
                            if !store.connected, let err = store.errorBanner {
                                Text(err)
                                    .font(.system(size: 12))
                                    .foregroundColor(.red)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 24)
                            }
                        }
                        .padding(.top, 60)
                    } else {
                        ForEach(store.messages) { msg in
                            messageRow(msg)
                                .id(msg.id)
                        }
                    }
                    Color.clear.frame(height: 1).id("BOTTOM")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: store.messages.count) { _ in
                withAnimation(.easeOut(duration: 0.22)) {
                    proxy.scrollTo("BOTTOM", anchor: .bottom)
                }
            }
        }
    }

    @ViewBuilder
    private func messageRow(_ msg: ChatMessage) -> some View {
        if msg.role == "user" {
            HStack {
                Spacer(minLength: 48)
                VStack(alignment: .trailing, spacing: 6) {
                    if let imgs = msg.images, !imgs.isEmpty {
                        ForEach(imgs, id: \.self) { src in
                            base64ImageView(src)
                        }
                    }
                    if !msg.text.isEmpty {
                        Text(msg.text)
                            .font(.system(size: 15))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(Color(red: 0, green: 0.48, blue: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if let imgs = msg.images, !imgs.isEmpty {
                    ForEach(imgs, id: \.self) { src in
                        base64ImageView(src)
                    }
                }
                if !msg.text.isEmpty {
                    Text(.init(msg.text))
                        .font(.system(size: 15))
                        .foregroundColor(.primary)
                        .textSelection(.enabled)
                }
                Button {
                    UIPasteboard.general.string = msg.text
                    copiedId = msg.id
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                        if copiedId == msg.id { copiedId = nil }
                    }
                } label: {
                    Image(systemName: copiedId == msg.id ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 14))
                        .foregroundColor(copiedId == msg.id ? .green : .secondary)
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func base64ImageView(_ dataUrl: String) -> some View {
        if let comma = dataUrl.firstIndex(of: ","),
           let data = Data(base64Encoded: String(dataUrl[dataUrl.index(after: comma)...])),
           let uiImg = UIImage(data: data) {
            Image(uiImage: uiImg)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 260, maxHeight: 260)
                .cornerRadius(12)
        }
    }

    // MARK: - 审批动作栏
    @ViewBuilder
    private var actionBar: some View {
        if !store.actions.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(store.actions) { act in
                        Button(act.text) {
                            Task { await store.triggerAction(act.text) }
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color(red: 0, green: 0.48, blue: 1))
                        .foregroundColor(.white)
                        .cornerRadius(10)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
            .background(Color(.systemBackground))
        }
    }

    // MARK: - 底部 ChatGPT 风格输入栏
    private var composerBar: some View {
        VStack(spacing: 8) {
            if !store.pendingImages.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.pendingImages) { item in
                            ZStack(alignment: .topTrailing) {
                                Image(uiImage: item.image)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 58, height: 58)
                                    .clipped()
                                    .cornerRadius(10)
                                Button {
                                    store.pendingImages.removeAll { $0.id == item.id }
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 16))
                                        .foregroundColor(.white)
                                        .background(Color.black.opacity(0.6).clipShape(Circle()))
                                }
                                .offset(x: 4, y: -4)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                }
            }

            HStack(spacing: 8) {
                PhotosPicker(selection: $pickerItems, maxSelectionCount: 6, matching: .images) {
                    Image(systemName: "plus")
                        .font(.system(size: 20, weight: .regular))
                        .foregroundColor(.primary)
                        .frame(width: 36, height: 36)
                }

                TextField("输入指令发送给 Antigravity...", text: $store.inputText)
                    .font(.system(size: 15))
                    .focused($inputFocused)
                    .submitLabel(.send)
                    .onSubmit {
                        Task { await store.sendMessage() }
                    }

                let showStop = store.isRunning && store.inputText.trimmingCharacters(in: .whitespaces).isEmpty && store.pendingImages.isEmpty
                Button {
                    if showStop {
                        Task { await store.stopTask() }
                    } else {
                        Task { await store.sendMessage() }
                    }
                } label: {
                    ZStack {
                        Circle()
                            .fill(Color(red: 0, green: 0.48, blue: 1))
                            .frame(width: 34, height: 34)
                        if showStop {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.white)
                                .frame(width: 12, height: 12)
                        } else {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(.white)
                        }
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color(.secondarySystemBackground))
            .clipShape(Capsule())
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .background(Color(.systemBackground))
    }

    // MARK: - 历史会话抽屉
    private var drawerOverlay: some View {
        ZStack(alignment: .leading) {
            Color.black.opacity(0.4)
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation(.easeOut(duration: 0.2)) { showDrawer = false }
                }

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("历史会话")
                        .font(.system(size: 16, weight: .semibold))
                    Spacer()
                    Button("+ 新建") {
                        withAnimation(.easeOut(duration: 0.2)) { showDrawer = false }
                        Task { await store.switchChat("/") }
                    }
                    .font(.system(size: 14, weight: .medium))
                }
                .padding(16)
                Divider()

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        let grouped = Dictionary(grouping: store.chats, by: { $0.group ?? "对话列表" })
                        let order = store.chats.reduce(into: [String]()) { arr, c in
                            let g = c.group ?? "对话列表"
                            if !arr.contains(g) { arr.append(g) }
                        }
                        ForEach(order, id: \.self) { grp in
                            Text(grp)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 14)
                                .padding(.top, 10)
                                .padding(.bottom, 2)
                            ForEach(grouped[grp] ?? []) { c in
                                Button {
                                    withAnimation(.easeOut(duration: 0.2)) { showDrawer = false }
                                    Task { await store.switchChat(c.href) }
                                } label: {
                                    Text(c.name)
                                        .font(.system(size: 14, weight: c.active ? .semibold : .regular))
                                        .foregroundColor(c.active ? Color(red: 0, green: 0.48, blue: 1) : .primary)
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 9)
                                        .background(c.active ? Color.blue.opacity(0.12) : Color.clear)
                                        .cornerRadius(8)
                                }
                                .padding(.horizontal, 8)
                            }
                        }
                    }
                    .padding(.vertical, 8)
                }
            }
            .frame(width: 285)
            .background(Color(.systemBackground))
            .gesture(
                DragGesture(minimumDistance: 30)
                    .onEnded { val in
                        if val.translation.width < -50 {
                            withAnimation(.easeOut(duration: 0.2)) { showDrawer = false }
                        }
                    }
            )
        }
    }

    // MARK: - 设置面板
    private var settingsSheet: some View {
        NavigationView {
            Form {
                Section("服务器连接地址") {
                    TextField("http://192.168.1.100:3000", text: $store.serverURL)
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                }
                Section("外观与交互") {
                    Picker("外观主题", selection: $store.themeMode) {
                        Text("跟随系统").tag("auto")
                        Text("明亮模式").tag("light")
                        Text("暗夜模式").tag("dark")
                    }
                    Toggle("工作时插话直发", isOn: $store.interruptMode)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        showSettings = false
                        Task { await store.refresh() }
                    }
                }
            }
        }
    }

    private func optionSheet(type: String) -> some View {
        NavigationView {
            List {
                if optionItems.isEmpty {
                    Text("正在读取选项...").foregroundColor(.secondary)
                } else {
                    ForEach(optionItems) { item in
                        Button(item.text) {
                            optionSheetType = nil
                            Task { await store.selectOption(type: type, index: item.index) }
                        }
                        .disabled(item.disabled ?? false)
                    }
                    if type == "model" {
                        Button("📊 查看额度剩余量") {
                            optionSheetType = nil
                            quotaText = "正在查询最新额度..."
                            showQuota = true
                            Task { quotaText = await store.fetchQuota() }
                        }
                        .foregroundColor(.blue)
                    }
                }
            }
            .navigationTitle(type == "mode" ? "切换权限模式" : "切换 AI 模型")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { optionSheetType = nil }
                }
            }
        }
    }
    private var quotaSheet: some View {
        NavigationView {
            ScrollView {
                Text(quotaText)
                    .font(.system(size: 15))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            .navigationTitle("模型额度剩余量")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { showQuota = false }
                }
            }
        }
    }
}

struct OptionSheetWrapper: Identifiable {
    var id: String { type }
    let type: String
}

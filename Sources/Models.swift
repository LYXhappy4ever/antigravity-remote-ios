import Foundation
import SwiftUI

struct ChatSession: Codable, Identifiable, Equatable {
    var id: String { href }
    let href: String
    let name: String
    let active: Bool
    let group: String?
}

struct ChatMessage: Codable, Identifiable, Equatable {
    let id: String
    let role: String
    let text: String
    let images: [String]?
}

struct ActionItem: Codable, Identifiable, Equatable {
    var id: String { text }
    let text: String
    let aria: String?
}

struct NativeState: Codable {
    let connected: Bool
    let title: String?
    let model: String?
    let mode: String?
    let isRunning: Bool?
    let chats: [ChatSession]?
    let messages: [ChatMessage]?
    let actions: [ActionItem]?
    let path: String?
}

struct OptionItem: Codable, Identifiable {
    var id: Int { index }
    let index: Int
    let text: String
    let disabled: Bool?
}

struct OptionsResponse: Codable {
    let ok: Bool
    let items: [OptionItem]?
}

struct SelectedImageItem: Identifiable {
    let id = UUID()
    let data: Data
    let image: UIImage
    var dataUrl: String {
        "data:image/jpeg;base64," + data.base64EncodedString()
    }
}

struct QuotaResponse: Codable {
    let ok: Bool
    let text: String?
}

@MainActor
class RemoteStore: ObservableObject {
    @AppStorage("ag_server_url") var serverURL: String = "http://192.168.1.100:3000"
    @AppStorage("ag_interrupt") var interruptMode: Bool = false
    @AppStorage("ag_theme") var themeMode: String = "auto" // auto, light, dark

    @Published var connected = false
    @Published var title = "Antigravity"
    @Published var model = "默认模型"
    @Published var mode = "标准模式"
    @Published var isRunning = false
    @Published var chats: [ChatSession] = []
    @Published var messages: [ChatMessage] = []
    @Published var actions: [ActionItem] = []
    @Published var currentPath = ""

    @Published var inputText = ""
    @Published var pendingImages: [SelectedImageItem] = []
    @Published var isSending = false
    @Published var errorBanner: String?

    private var timer: Timer?

    func startPolling() {
        stopPolling()
        Task { await refresh() }
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.refresh()
            }
        }
    }

    func stopPolling() {
        timer?.invalidate()
        timer = nil
    }

    private func endpoint(_ path: String) -> URL? {
        let base = serverURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return URL(string: base + path)
    }

    func refresh() async {
        guard let url = endpoint("/api/native/state") else { return }
        var req = URLRequest(url: url)
        req.timeoutInterval = 3
        do {
            let (data, _) = try await URLSession.shared.data(for: req)
            let state = try JSONDecoder().decode(NativeState.self, from: data)
            self.connected = state.connected
            if state.connected {
                self.title = state.title ?? "Antigravity"
                self.model = (state.model?.isEmpty == false) ? state.model! : "默认模型"
                self.mode = (state.mode?.isEmpty == false) ? state.mode! : "标准模式"
                self.isRunning = state.isRunning ?? false
                self.chats = state.chats ?? []
                if let msgs = state.messages, !self.isSending {
                    self.messages = msgs
                }
                self.actions = state.actions ?? []
                self.currentPath = state.path ?? ""
                self.errorBanner = nil
            }
        } catch {
            self.connected = false
            self.errorBanner = error.localizedDescription
        }
    }

    func sendMessage() async {
        let txt = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        let imgs = pendingImages
        if txt.isEmpty && imgs.isEmpty { return }

        isSending = true
        let displayTxt = txt.isEmpty ? "请看图片" : txt
        let optimistic = ChatMessage(
            id: "opt_\(UUID().uuidString)",
            role: "user",
            text: displayTxt,
            images: imgs.map { $0.dataUrl }
        )
        messages.append(optimistic)
        inputText = ""
        pendingImages = []

        defer { isSending = false }

        do {
            if !imgs.isEmpty, let upUrl = endpoint("/api/upload-image") {
                var req = URLRequest(url: upUrl)
                req.httpMethod = "POST"
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                let payload = ["images": imgs.map { ["dataUrl": $0.dataUrl] }]
                req.httpBody = try JSONSerialization.data(withJSONObject: payload)
                _ = try await URLSession.shared.data(for: req)
                try await Task.sleep(nanoseconds: 450_000_000)
            }
            if let sendUrl = endpoint("/api/send") {
                var req = URLRequest(url: sendUrl)
                req.httpMethod = "POST"
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                let payload: [String: Any] = [
                    "text": displayTxt,
                    "hasImages": !imgs.isEmpty,
                    "interrupt": interruptMode
                ]
                req.httpBody = try JSONSerialization.data(withJSONObject: payload)
                _ = try await URLSession.shared.data(for: req)
                try await Task.sleep(nanoseconds: 450_000_000)
                await refresh()
            }
        } catch {
            errorBanner = "发送失败：\(error.localizedDescription)"
        }
    }

    func stopTask() async {
        guard let url = endpoint("/api/stop") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        _ = try? await URLSession.shared.data(for: req)
        await refresh()
    }

    func switchChat(_ href: String) async {
        guard let url = endpoint("/api/switch") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["href": href])
        _ = try? await URLSession.shared.data(for: req)
        try? await Task.sleep(nanoseconds: 350_000_000)
        await refresh()
    }

    func fetchOptions(type: String) async -> [OptionItem] {
        guard let url = endpoint("/api/options?type=\(type)") else { return [] }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let res = try JSONDecoder().decode(OptionsResponse.self, from: data)
            return res.items ?? []
        } catch {
            return []
        }
    }

    func selectOption(type: String, index: Int) async {
        guard let url = endpoint("/api/select-option") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["type": type, "index": index])
        _ = try? await URLSession.shared.data(for: req)
        try? await Task.sleep(nanoseconds: 350_000_000)
        await refresh()
    }

    func triggerAction(_ text: String) async {
        guard let url = endpoint("/api/action") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["text": text])
        _ = try? await URLSession.shared.data(for: req)
        await refresh()
    }

    func fetchQuota() async -> String {
        guard let url = endpoint("/api/quota") else { return "服务器地址无效" }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let res = try JSONDecoder().decode(QuotaResponse.self, from: data)
            return (res.text?.isEmpty == false) ? res.text! : "暂时未能读取到额度信息"
        } catch {
            return "查询失败：\(error.localizedDescription)"
        }
    }
}

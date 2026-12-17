import Foundation
import UIKit
import WebKit
import Security

// Only the bundled UI may use this fixed HTTPS endpoint.
final class AdminBridge: NSObject, WKScriptMessageHandlerWithReply, URLSessionTaskDelegate {
    private let endpoint = URL(string: "https://script.google.com/macros/s/AKfycbzb6ZsHhlwHcHkm0kYsk8nOFmYj_X3BOLkUYOpAkLRkw56iatNY38M7urLqguR9yCnD/exec")!
    private let allowed: Set<String> = ["adminLogin", "adminLogout", "adminVerify", "getDevices", "getLogs", "approveRequest", "generateKey", "rejectRequest", "blockDevice", "unblockDevice", "extendLicense", "revokeLicense", "resetDevice", "changeAdminKey", "ping"]

    private let sessionService = "com.hitv.admin.session.v1"
    private let sessionAccount = "admin-token"

    private func sessionQuery() -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: sessionService,
         kSecAttrAccount as String: sessionAccount]
    }

    private func handleStoredSession(_ action: String, payload: [String: Any], reply: (Any?, String?) -> Void) {
        let query = sessionQuery()
        switch action {
        case "nativeSessionRead":
            var read = query
            read[kSecReturnData as String] = true
            read[kSecMatchLimit as String] = kSecMatchLimitOne
            var result: CFTypeRef?
            let status = SecItemCopyMatching(read as CFDictionary, &result)
            if status == errSecItemNotFound { reply("{\"ok\":true,\"value\":\"\"}", nil); return }
            guard status == errSecSuccess, let data = result as? Data,
                  let token = String(data: data, encoding: .utf8),
                  token.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil else {
                reply(nil, "Không đọc được phiên đăng nhập trong Keychain."); return
            }
            // Token validated above: only lowercase hex, safe in this JSON string.
            reply("{\"ok\":true,\"value\":\"\(token)\"}", nil)
        case "nativeSessionSave":
            guard let token = payload["value"] as? String,
                  token.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil else {
                reply(nil, "Token không hợp lệ."); return
            }
            let data = Data(token.utf8)
            let changes: [String: Any] = [kSecValueData as String: data]
            var status = SecItemUpdate(query as CFDictionary, changes as CFDictionary)
            if status == errSecItemNotFound {
                var add = query
                add[kSecValueData as String] = data
                add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
                status = SecItemAdd(add as CFDictionary, nil)
            }
            if status == errSecSuccess { reply("{\"ok\":true}", nil) }
            else { reply(nil, "Không lưu được phiên đăng nhập trong Keychain.") }
        case "nativeSessionClear":
            let status = SecItemDelete(query as CFDictionary)
            if status == errSecSuccess || status == errSecItemNotFound { reply("{\"ok\":true}", nil) }
            else { reply(nil, "Không xóa được phiên đăng nhập trong Keychain.") }
        default: reply(nil, "Hành động không hợp lệ.")
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage, replyHandler: @escaping (Any?, String?) -> Void) {
        guard message.frameInfo.isMainFrame,
              let source = message.frameInfo.request.url,
              let local = Bundle.main.url(forResource: "Index", withExtension: "html"),
              source.isFileURL, source.standardizedFileURL.path == local.standardizedFileURL.path,
              let body = message.body as? String, let data = body.data(using: .utf8), data.count <= 12000,
              let payload = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let action = payload["action"] as? String else {
            replyHandler(nil, "Yêu cầu nội bộ không hợp lệ."); return
        }
        if ["nativeSessionRead", "nativeSessionSave", "nativeSessionClear"].contains(action) {
            handleStoredSession(action, payload: payload, reply: replyHandler)
            return
        }
        if action == "nativeCopy" {
            guard let text = payload["text"] as? String, !text.isEmpty, text.count <= 512 else { replyHandler(nil, "Không có KEY để sao chép."); return }
            DispatchQueue.main.async {
                UIPasteboard.general.setItems([["public.utf8-plain-text": text]], options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)])
                replyHandler("{\"ok\":true}", nil)
            }
            return
        }
        guard allowed.contains(action) else { replyHandler(nil, "Hành động không được hỗ trợ."); return }
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 35)
        request.httpMethod = "POST"
        request.setValue("text/plain;charset=UTF-8", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = data
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 35
        config.timeoutIntervalForResource = 50
        config.httpShouldSetCookies = false
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        session.dataTask(with: request) { data, response, error in
            defer { session.finishTasksAndInvalidate() }
            func finish(_ value: String?, _ problem: String?) { DispatchQueue.main.async { replyHandler(value, problem) } }
            if let error = error as NSError? {
                finish(nil, error.code == NSURLErrorTimedOut ? "Máy chủ phản hồi quá chậm. Hãy thử lại." : "Không kết nối được máy chủ. Kiểm tra mạng."); return
            }
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                finish(nil, "Máy chủ từ chối yêu cầu. Kiểm tra URL /exec và quyền triển khai."); return
            }
            guard let data = data, data.count <= 10_000_000,
                  let result = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], result["ok"] is Bool,
                  let text = String(data: data, encoding: .utf8) else {
                finish(nil, "Máy chủ không trả JSON hợp lệ. Kiểm tra doPost và quyền truy cập Apps Script."); return
            }
            finish(text, nil)
        }.resume()
    }

    // ContentService returns a short-lived HTTPS URL at script.googleusercontent.com.
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        guard let url = request.url, url.scheme == "https", url.host == "script.googleusercontent.com", request.httpMethod == "GET" || request.httpMethod == "HEAD" else {
            completionHandler(nil); return
        }
        completionHandler(request)
    }
}

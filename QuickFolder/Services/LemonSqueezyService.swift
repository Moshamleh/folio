import Foundation
import AppKit // Needed for NSWorkspace

enum LemonSqueezyError: Error {
    case invalidURL
    case requestFailed(String)
    case decodeFailed
}

struct LemonVerifyResponse: Decodable {
    let valid: Bool
    let plan: String?
    let expiresAt: String?
}

final class LemonSqueezyService {
    static func isValidVerifyURL(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https"
    }

    @discardableResult
    func openCheckout(url: URL) -> Result<Void, LemonSqueezyError> {
        // BuildConfig gate: do not perform action when licensing disabled
        if !BuildConfig.enableLicensing {
            AppLog.info("Licensing disabled (BuildConfig) — skipping openCheckout")
            return .success(())
        }
        guard Self.isValidVerifyURL(url) else { return .failure(.invalidURL) }
        if NSWorkspace.shared.open(url) { return .success(()) }
        return .failure(.requestFailed("Failed to open checkout URL"))
    }

    func verifyLicense(verifyEndpoint: URL, licenseKey: String, productID: Int?, completion: @escaping (Result<LemonVerifyResponse, LemonSqueezyError>) -> Void) {
        // BuildConfig gate: return benign result and do not network
        if !BuildConfig.enableLicensing {
            AppLog.info("Licensing disabled (BuildConfig) — skipping verifyLicense")
            completion(.success(LemonVerifyResponse(valid: false, plan: nil, expiresAt: nil)))
            return
        }
        guard Self.isValidVerifyURL(verifyEndpoint) else {
            completion(.failure(.invalidURL)); return
        }
        var comps = URLComponents(url: verifyEndpoint, resolvingAgainstBaseURL: false)!
        var items = [URLQueryItem(name: "key", value: licenseKey)]
        if let pid = productID { items.append(.init(name: "product", value: String(pid))) }
        comps.queryItems = items
        var req = URLRequest(url: comps.url!)
        req.httpMethod = "GET"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: req) { data, _, err in
            if let err = err { completion(.failure(.requestFailed(err.localizedDescription))); return }
            guard let data = data else { completion(.failure(.requestFailed("Empty response"))); return }
            do {
                let r = try JSONDecoder().decode(LemonVerifyResponse.self, from: data)
                completion(.success(r))
            } catch {
                completion(.failure(.decodeFailed))
            }
        }.resume()
    }
}
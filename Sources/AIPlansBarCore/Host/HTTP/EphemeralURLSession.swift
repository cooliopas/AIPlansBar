import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Shared ephemeral URLSession for API/OAuth requests.
/// Disables disk URLCache, persistent cookie storage, and credential storage so macOS
/// never creates or writes `Cache.db` / `httpstorages.sqlite` WAL files in the background.
public enum EphemeralURLSession {
    public static let shared: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.waitsForConnectivity = false
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        return URLSession(configuration: config)
    }()
}

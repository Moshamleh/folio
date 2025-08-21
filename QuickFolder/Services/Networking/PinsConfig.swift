enum PinsConfig {
    // Owner flips this to true when serving from a custom domain with pinning configured
    static let enabled = false
    // Base64-encoded SHA256 of the server certificate's public key (SPKI)
    static let allowedSPKIs: [String] = []
}
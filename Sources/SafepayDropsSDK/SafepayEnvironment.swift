public enum SafepayEnvironment {
    case local
    case development
    case sandbox
    case production

    var baseURL: String {
        switch self {
        case .local:       return "http://localhost:3000/drops"
        case .development: return "https://dev.api.getsafepay.com/drops"
        case .sandbox:     return "https://sandbox.api.getsafepay.com/drops"
        case .production:  return "https://getsafepay.com/drops"
        }
    }

    var identifier: String {
        switch self {
        case .local:       return "local"
        case .development: return "development"
        case .sandbox:     return "sandbox"
        case .production:  return "production"
        }
    }
}

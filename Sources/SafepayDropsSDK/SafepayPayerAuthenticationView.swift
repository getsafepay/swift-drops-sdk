import UIKit
import WebKit

public final class SafepayPayerAuthenticationView: UIView {

    public weak var delegate: SafepayPayerAuthenticationDelegate?

    private var webView: WKWebView!
    private var configuration: SafepayPayerAuthenticationConfiguration?
    private var bridgeOrigin: String?
    private var pageLoaded = false
    private var pendingMessages: [PendingBridgeMessage] = []
    private var inflightAcks: [String: (message: PendingBridgeMessage, timer: Timer)] = [:]

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupWebView()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupWebView()
    }

    public func configure(_ configuration: SafepayPayerAuthenticationConfiguration) {
        self.configuration = configuration

        let origin = extractOrigin(from: configuration.environment.baseURL)
        bridgeOrigin = origin

        let encodedOrigin = origin.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? origin
        let urlString = "\(configuration.environment.baseURL)/authlink?parentOrigin=\(encodedOrigin)"

        pageLoaded = false
        pendingMessages.removeAll()
        clearInflightAcks()

        if let url = URL(string: urlString) {
            webView.load(URLRequest(url: url))
        }

        enqueue(payload: buildPropertyUpdatePayload(configuration), expectAck: true)
    }

    public func dispose() {
        clearInflightAcks()
        pendingMessages.removeAll()
        webView.configuration.userContentController.removeScriptMessageHandler(forName: Self.bridgeName)
        webView.navigationDelegate = nil
        webView.stopLoading()
        webView.removeFromSuperview()
    }

    // MARK: - Setup

    private func setupWebView() {
        let userContentController = WKUserContentController()
        // Weak proxy breaks the retain cycle: WKUserContentController strongly retains its
        // message handlers, which would otherwise pin this view in memory permanently.
        userContentController.add(WeakScriptMessageHandler(self), name: Self.bridgeName)
        userContentController.addUserScript(
            WKUserScript(
                source: buildBridgeShimScript(),
                injectionTime: .atDocumentStart,
                forMainFrameOnly: false
            )
        )

        let webConfig = WKWebViewConfiguration()
        webConfig.userContentController = userContentController

        webView = WKWebView(frame: .zero, configuration: webConfig)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.navigationDelegate = self
        webView.translatesAutoresizingMaskIntoConstraints = false

        addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: topAnchor),
            webView.leadingAnchor.constraint(equalTo: leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    private func buildBridgeShimScript() -> String {
        """
        (function() {
          if (window.__safepaySwiftDropsBridgeInstalled) { return; }
          window.__safepaySwiftDropsBridgeInstalled = true;
          window.ReactNativeWebView = {
            postMessage: function(payload) {
              if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.\(Self.bridgeName)) {
                window.webkit.messageHandlers.\(Self.bridgeName).postMessage(String(payload));
              }
            }
          };
        })();
        """
    }

    // MARK: - Message queue

    private func enqueue(payload: [String: Any], expectAck: Bool) {
        var enriched = payload
        if expectAck {
            enriched["messageId"] = UUID().uuidString
        }
        pendingMessages.append(PendingBridgeMessage(payload: enriched, expectAck: expectAck, retriesLeft: Self.maxRetries))
        flushPendingMessages()
    }

    private func flushPendingMessages() {
        guard pageLoaded, bridgeOrigin != nil else { return }
        let queue = pendingMessages
        pendingMessages.removeAll()
        queue.forEach { dispatch(message: $0) }
    }

    private func dispatch(message: PendingBridgeMessage) {
        guard let origin = bridgeOrigin,
              let payloadData = try? JSONSerialization.data(withJSONObject: message.payload),
              let payloadJSON = String(data: payloadData, encoding: .utf8) else { return }

        // jsonQuote produces a JSON string literal (with surrounding quotes and all escapes)
        // matching Android's JSONObject.quote() — safe to embed directly into JS source.
        let quotedPayload = jsonQuote(payloadJSON)
        let quotedOrigin = jsonQuote(origin)

        let script = """
        (function() {
          if (window.postMessage) {
            window.postMessage(JSON.parse(\(quotedPayload)), \(quotedOrigin));
          }
        })();
        """

        webView.evaluateJavaScript(script, completionHandler: nil)

        guard message.expectAck,
              let messageId = message.payload["messageId"] as? String,
              !messageId.isEmpty else { return }

        let timer = Timer.scheduledTimer(withTimeInterval: Self.ackTimeoutSeconds, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            self.inflightAcks.removeValue(forKey: messageId)
            if message.retriesLeft > 0 {
                self.pendingMessages.append(PendingBridgeMessage(
                    payload: message.payload,
                    expectAck: message.expectAck,
                    retriesLeft: message.retriesLeft - 1
                ))
                self.flushPendingMessages()
            }
        }
        inflightAcks[messageId] = (message: message, timer: timer)
    }

    private func clearInflightAcks() {
        inflightAcks.values.forEach { $0.timer.invalidate() }
        inflightAcks.removeAll()
    }

    // MARK: - Inbound message handling

    private func handleBridgeMessage(_ rawPayload: String) {
        guard let data = rawPayload.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }

        let name = json["name"] as? String ?? ""
        let detail = json["detail"] as? [String: Any]

        switch name {
        case "safepay-inframe__ack":
            handleAck(detail: detail)

        case "safepay-inframe__ready":
            flushPendingMessages()

        case "safepay-inframe__cardinal-3ds__success":
            delegate?.onPayerAuthenticationSuccess(data: PayerAuthenticationSuccessData(
                tracker: detail?["tracker"] as? String ?? "",
                requestId: detail?["request_id"] as? String,
                paymentMethod: detail?["payment_method"] as? String,
                authorization: detail?["authorization"] as? String
            ))

        case "safepay-inframe__cardinal-3ds__failure":
            delegate?.onPayerAuthenticationFailure(data: PayerAuthenticationErrorData(
                tracker: detail?["tracker"] as? String ?? "",
                requestId: detail?["request_id"] as? String,
                error: detail?["error"] as? String ?? ""
            ))

        case "safepay-inframe__enrollment__required":
            delegate?.onPayerAuthenticationRequired(data: payerAuthData(from: detail))

        case "safepay-inframe__enrollment__frictionless":
            delegate?.onPayerAuthenticationFrictionless(data: payerAuthData(from: detail))

        case "safepay-inframe__enrollment__failed":
            delegate?.onPayerAuthenticationUnavailable(data: payerAuthData(from: detail))

        case "safepay-error":
            let errorObject = detail?["error"] as? [String: Any]
            delegate?.onSafepayError(error: SafepayErrorData(
                message: errorObject?["message"] as? String,
                status: errorObject?["status"] as? Int,
                raw: rawPayload
            ))

        default:
            break
        }
    }

    private func handleAck(detail: [String: Any]?) {
        guard let messageId = detail?["messageId"] as? String, !messageId.isEmpty else { return }
        guard let entry = inflightAcks.removeValue(forKey: messageId) else { return }
        entry.timer.invalidate()
    }

    // MARK: - Helpers

    private func payerAuthData(from detail: [String: Any]?) -> PayerAuthenticationData {
        let tracker = (detail?["tracker"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? configuration?.tracker ?? ""
        let requestId = (detail?["request_id"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let errorMessage = (detail?["errorMessage"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        return PayerAuthenticationData(tracker: tracker, requestId: requestId, errorMessage: errorMessage)
    }

    private func buildPropertyUpdatePayload(_ configuration: SafepayPayerAuthenticationConfiguration) -> [String: Any] {
        var properties: [String: Any] = [
            "environment": configuration.environment.identifier,
            "authToken": configuration.authToken,
            "tracker": configuration.tracker,
            "deviceDataCollectionJWT": configuration.deviceDataCollectionJWT,
            "deviceDataCollectionURL": configuration.deviceDataCollectionURL,
            "authorizationOptions": [
                "do_capture": configuration.authorizationOptions.doCapture,
                "do_card_on_file": configuration.authorizationOptions.doCardOnFile,
            ] as [String: Any],
        ]

        if let user = configuration.user {
            properties["user"] = user
        }

        if let billing = configuration.billing {
            var billingDict: [String: Any] = [
                "street_1": billing.street1,
                "city": billing.city,
                "country": billing.country,
            ]
            if let street2 = billing.street2 { billingDict["street_2"] = street2 }
            if let state = billing.state { billingDict["state"] = state }
            if let postalCode = billing.postalCode { billingDict["postal_code"] = postalCode }
            properties["billing"] = billingDict
        }

        return ["type": "safepay-property-update", "properties": properties]
    }

    private func extractOrigin(from urlString: String) -> String {
        guard let url = URL(string: urlString), let scheme = url.scheme, let host = url.host else {
            return urlString
        }
        if let port = url.port {
            return "\(scheme)://\(host):\(port)"
        }
        return "\(scheme)://\(host)"
    }

    // Equivalent to Android's JSONObject.quote() — wraps a string in JSON quotes with all
    // necessary escapes so it can be safely inlined into a JavaScript source string.
    private func jsonQuote(_ string: String) -> String {
        let escaped = string
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
            .replacingOccurrences(of: "\t", with: "\\t")
        return "\"\(escaped)\""
    }

    // MARK: - Types

    private struct PendingBridgeMessage {
        let payload: [String: Any]
        let expectAck: Bool
        let retriesLeft: Int
    }

    // MARK: - Constants

    private static let bridgeName = "SafepayDropsBridge"
    private static let ackTimeoutSeconds: TimeInterval = 1.5
    private static let maxRetries = 3
}

// MARK: - WKNavigationDelegate

extension SafepayPayerAuthenticationView: WKNavigationDelegate {
    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // Inject again on finish as a fallback for browsers that don't support atDocumentStart.
        webView.evaluateJavaScript(buildBridgeShimScript(), completionHandler: nil)
        pageLoaded = true
        flushPendingMessages()
    }
}

// MARK: - WKScriptMessageHandler

extension SafepayPayerAuthenticationView: WKScriptMessageHandler {
    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == Self.bridgeName, let payload = message.body as? String else { return }
        handleBridgeMessage(payload)
    }
}

// MARK: - Weak proxy

private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?

    init(_ target: WKScriptMessageHandler) {
        self.target = target
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}

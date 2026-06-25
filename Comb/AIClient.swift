import Foundation

// MARK: - Configuration

/// The app talks to OpenRouter's chat-completions API through the same proven plumbing the scaffold
/// shipped with. Only OCR'd, digit-redacted statement TEXT is ever sent — never the photo, never an
/// account, never a bank login. The model is instructed to return ONLY a JSON object matching the
/// decoder's shape.
enum AIConfig {
    /// OpenRouter chat-completions endpoint (the Worker base the scaffold uses).
    static let endpoint = URL(string: "https://openrouter.ai/api/v1/chat/completions")!

    /// Embedded OpenRouter key (owner-approved, free key). Lives only client-side per the scaffold.
    static let apiKey = "__OPENROUTER_KEY__"

    /// Model used for both parsing and cancel-script generation.
    static let model = "openai/gpt-4o-mini"

    static let parseMaxTokens = 1600
    static let scriptMaxTokens = 700
    static let temperature = 0.2

    /// Network timeout so a stalled call can never hang the UI forever.
    static let timeout: TimeInterval = 30

    /// Per-user, app-side daily cap on AI calls. Successful calls count against it.
    static let dailyCallLimit = 25
}

// MARK: - Wire types

/// What Call 1 returns: the parsed statement.
struct ParsedStatement: Codable {
    var sourceLabel: String
    var currency: String
    var charges: [WireCharge]

    enum CodingKeys: String, CodingKey { case sourceLabel, currency, charges }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sourceLabel = (try? c.decode(String.self, forKey: .sourceLabel)) ?? ""
        currency = (try? c.decode(String.self, forKey: .currency)) ?? "USD"
        charges = (try? c.decode([WireCharge].self, forKey: .charges)) ?? []
    }

    init(sourceLabel: String, currency: String, charges: [WireCharge]) {
        self.sourceLabel = sourceLabel
        self.currency = currency
        self.charges = charges
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(sourceLabel, forKey: .sourceLabel)
        try c.encode(currency, forKey: .currency)
        try c.encode(charges, forKey: .charges)
    }

    var isUsable: Bool { !charges.isEmpty }
}

/// One parsed line item off the wire. Tolerant of loose model output.
struct WireCharge: Codable {
    var merchantRaw: String = ""
    var merchantClean: String = ""
    var amount: Double = 0
    var date: String = ""
    var category: String = ""
    var cadence: String = "monthly"
    var flagType: String? = nil
    var severity: String = "low"
    var rationale: String = ""
    var estAnnualBleed: Double = 0

    enum CodingKeys: String, CodingKey {
        case merchantRaw, merchantClean, merchant, amount, date, category
        case cadence, flagType, severity, rationale, estAnnualBleed
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let raw = (try? c.decode(String.self, forKey: .merchantRaw))
            ?? (try? c.decode(String.self, forKey: .merchant)) ?? ""
        merchantRaw = raw
        merchantClean = (try? c.decode(String.self, forKey: .merchantClean)) ?? raw
        amount = WireCharge.number(c, .amount)
        date = (try? c.decode(String.self, forKey: .date)) ?? ""
        category = (try? c.decode(String.self, forKey: .category)) ?? ""
        cadence = (try? c.decode(String.self, forKey: .cadence)) ?? "monthly"
        // flagType: model may send null / "none" / "" for an unflagged charge.
        if let f = try? c.decode(String.self, forKey: .flagType),
           !f.isEmpty, f.lowercased() != "none", f.lowercased() != "null" {
            flagType = f
        }
        severity = (try? c.decode(String.self, forKey: .severity)) ?? "low"
        rationale = (try? c.decode(String.self, forKey: .rationale)) ?? ""
        estAnnualBleed = WireCharge.number(c, .estAnnualBleed)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(merchantRaw, forKey: .merchantRaw)
        try c.encode(merchantClean, forKey: .merchantClean)
        try c.encode(amount, forKey: .amount)
        try c.encode(date, forKey: .date)
        try c.encode(category, forKey: .category)
        try c.encode(cadence, forKey: .cadence)
        try c.encodeIfPresent(flagType, forKey: .flagType)
        try c.encode(severity, forKey: .severity)
        try c.encode(rationale, forKey: .rationale)
        try c.encode(estAnnualBleed, forKey: .estAnnualBleed)
    }

    /// Decode a numeric field whether the model returns a number or a "$12.99"/"12.99" string.
    private static func number(_ c: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> Double {
        if let d = try? c.decode(Double.self, forKey: key) { return d }
        if let s = try? c.decode(String.self, forKey: key) {
            let cleaned = s.filter { "0123456789.-".contains($0) }
            return Double(cleaned) ?? 0
        }
        return 0
    }

    // MARK: Mapping to domain enums

    var cadenceEnum: Cadence {
        switch cadence.lowercased() {
        case "annual", "yearly", "year": return .annual
        case "onetime", "one-time", "once", "one_time": return .oneTime
        default: return .monthly
        }
    }

    var flagTypeEnum: FlagType? {
        guard let raw = flagType?.lowercased() else { return nil }
        if raw.contains("forgot") || raw.contains("sub") { return .forgottenSub }
        if raw.contains("trial") { return .trialToPaid }
        if raw.contains("fee") { return .feeCreep }
        if raw.contains("dupl") { return .duplicate }
        if raw.contains("hike") || raw.contains("price") || raw.contains("increase") { return .priceHike }
        return .forgottenSub
    }

    var severityEnum: Severity {
        switch severity.lowercased() {
        case "high": return .high
        case "medium", "med": return .medium
        default: return .low
        }
    }
}

/// What Call 2 returns: a cancel script for one merchant.
struct WireScript: Codable {
    var channel: String = "email"
    var bodyText: String = ""
    var contact: String = ""

    enum CodingKeys: String, CodingKey { case channel, bodyText, body, contact }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        channel = (try? c.decode(String.self, forKey: .channel)) ?? "email"
        bodyText = (try? c.decode(String.self, forKey: .bodyText))
            ?? (try? c.decode(String.self, forKey: .body)) ?? ""
        contact = (try? c.decode(String.self, forKey: .contact)) ?? ""
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(channel, forKey: .channel)
        try c.encode(bodyText, forKey: .bodyText)
        try c.encode(contact, forKey: .contact)
    }

    var isUsable: Bool { !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

// MARK: - Errors

enum AIError: Error, LocalizedError {
    case badResponse
    case http(Int)
    case decoding
    case unusable
    case rateLimited

    var errorDescription: String? {
        switch self {
        case .badResponse: return "No response from the service."
        case .http(let code): return "Service returned \(code)."
        case .decoding: return "Couldn't read the result."
        case .unusable: return "No charges could be read from that statement."
        case .rateLimited: return "Daily limit reached — resets tomorrow."
        }
    }
}

// MARK: - Daily rate limit (per-user, app-side)

enum AIRateLimiter {
    private static let countKey = "comb.ai.daily.count"
    private static let dayKey = "comb.ai.daily.day"

    private static var today: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    private static func rollIfNeeded(_ d: UserDefaults) {
        if d.string(forKey: dayKey) != today {
            d.set(today, forKey: dayKey)
            d.set(0, forKey: countKey)
        }
    }

    static func usedToday(_ d: UserDefaults = .standard) -> Int {
        rollIfNeeded(d)
        return d.integer(forKey: countKey)
    }

    static func canCall(_ d: UserDefaults = .standard) -> Bool {
        usedToday(d) < AIConfig.dailyCallLimit
    }

    static func recordCall(_ d: UserDefaults = .standard) {
        rollIfNeeded(d)
        d.set(d.integer(forKey: countKey) + 1, forKey: countKey)
    }
}

// MARK: - OpenRouter wire envelope

private struct ChatMessage: Encodable {
    let role: String
    let content: String
}

private struct ChatRequest: Encodable {
    struct ResponseFormat: Encodable { let type: String }
    let model: String
    let messages: [ChatMessage]
    let response_format: ResponseFormat
    let max_tokens: Int
    let temperature: Double
}

private struct ChatResponse: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable { let content: String? }
        let message: Message?
    }
    let choices: [Choice]
}

// MARK: - Client

/// Calls OpenRouter, builds prompts in the app, decodes strict-JSON into domain wire types.
/// Only OCR'd, digit-redacted statement text is ever sent.
final class AIClient {
    static let shared = AIClient()

    private let session: URLSession

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let cfg = URLSessionConfiguration.default
            cfg.timeoutIntervalForRequest = AIConfig.timeout
            cfg.timeoutIntervalForResource = AIConfig.timeout
            self.session = URLSession(configuration: cfg)
        }
    }

    /// Call 1 — parse an OCR'd statement into flagged charges.
    func parseStatement(ocrText: String, priorMerchants: [String] = []) async throws -> ParsedStatement {
        guard AIRateLimiter.canCall() else { throw AIError.rateLimited }

        let system = Self.parseSystemPrompt(priorMerchants: priorMerchants)
        let user = "STATEMENT TEXT (digit-redacted OCR):\n\(ocrText)"

        let content = try await chat(system: system, user: user, maxTokens: AIConfig.parseMaxTokens)
        let result: ParsedStatement = try decodeContent(content)
        guard result.isUsable else { throw AIError.unusable }
        AIRateLimiter.recordCall()
        return result
    }

    /// Call 2 — generate a copy-ready cancel script for one merchant.
    func cancelScript(merchant: String,
                      category: String,
                      amount: Double,
                      cadence: Cadence,
                      flag: FlagType?) async throws -> WireScript {
        guard AIRateLimiter.canCall() else { throw AIError.rateLimited }

        let system = Self.scriptSystemPrompt
        let user = Self.scriptUserMessage(merchant: merchant, category: category,
                                          amount: amount, cadence: cadence, flag: flag)

        let content = try await chat(system: system, user: user, maxTokens: AIConfig.scriptMaxTokens)
        let result: WireScript = try decodeContent(content)
        guard result.isUsable else { throw AIError.unusable }
        AIRateLimiter.recordCall()
        return result
    }

    // MARK: Prompts

    private static func parseSystemPrompt(priorMerchants: [String]) -> String {
        let dupeLine = priorMerchants.isEmpty
            ? "There is no prior statement history."
            : "Merchants the user already pays elsewhere (flag overlapping services as duplicates): \(priorMerchants.joined(separator: ", "))."
        return """
        You are a forensic statement auditor. You receive the OCR'd text of one bank or credit-card statement. Amounts may be partially digit-redacted for privacy; infer reasonable amounts from context and round figures where needed.

        Read EVERY line item. For each charge, decide if it deserves a flag:
        - forgottenSub: a recurring subscription the user has likely forgotten (small, monthly, low-engagement services).
        - trialToPaid: a charge that looks like a free trial that just converted to paid.
        - feeCreep: bank/card/service fees, surcharges, "convenience" or "maintenance" fees.
        - duplicate: two services that do the same thing, or a service the user already pays for. \(dupeLine)
        - priceHike: a recurring charge that appears higher than its typical/previous price.
        Leave flagType null for ordinary, expected purchases (groceries, gas, rent, one-off retail).

        \(dupeLine)

        Return ONLY a single JSON object — no markdown, no prose, no code fences — with EXACTLY this shape:
        {
          "sourceLabel": string,            // a short label for the statement, e.g. "Chase Sapphire" or "Checking" (max ~4 words)
          "currency": string,              // ISO code like "USD"; default "USD" if unclear
          "charges": [
            {
              "merchantRaw": string,        // the raw descriptor as printed
              "merchantClean": string,      // a clean human name, e.g. "Netflix"
              "amount": number,             // the charge amount as a number
              "date": string,               // the date as printed (any format), or "" if unknown
              "category": string,           // e.g. "Streaming", "Banking fee", "Software"
              "cadence": "oneTime" | "monthly" | "annual",
              "flagType": "forgottenSub" | "trialToPaid" | "feeCreep" | "duplicate" | "priceHike" | null,
              "severity": "low" | "medium" | "high",   // only meaningful when flagged
              "rationale": string,          // ONE plain-English sentence explaining the flag (empty when not flagged)
              "estAnnualBleed": number      // estimated yearly cost of this charge if it continues (0 when not flagged)
            }
          ]
        }

        Rules:
        - Include EVERY charge you can read, flagged or not.
        - estAnnualBleed for a monthly charge = amount * 12; for an annual charge = amount; for a one-time fee = amount.
        - Be specific and non-alarmist in "rationale".
        - Output valid JSON only.
        """
    }

    private static let scriptSystemPrompt = """
    You write short, firm, polite cancellation / dispute messages a user can copy and send to get rid of an unwanted charge.

    Return ONLY a single JSON object — no markdown, no prose, no code fences — with EXACTLY this shape:
    {
      "channel": "email" | "phone" | "chat" | "inApp" | "web",   // the best channel to cancel this kind of service
      "bodyText": string,   // the ready-to-send message (for "phone", a tight call script). First person, polite, unambiguous request to cancel and stop future billing. Include a placeholder like [Your Name] where needed.
      "contact": string     // where to send it, e.g. "support@<merchant>.com" or "the billing line on the back of your card", best-effort
    }
    Keep bodyText under ~120 words. Output valid JSON only.
    """

    private static func scriptUserMessage(merchant: String, category: String,
                                          amount: Double, cadence: Cadence, flag: FlagType?) -> String {
        let flagLine = flag.map { "Flag: \($0.label)." } ?? "Flag: unwanted recurring charge."
        return """
        Merchant: \(merchant)
        Category: \(category)
        Amount: \(Money.string(amount)) \(cadence.label.lowercased())
        \(flagLine)
        Write the cancel script.
        """
    }

    // MARK: Transport

    private func chat(system: String, user: String, maxTokens: Int) async throws -> String {
        var req = URLRequest(url: AIConfig.endpoint)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(AIConfig.apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("https://github.com/shimondeitel/comb", forHTTPHeaderField: "HTTP-Referer")
        req.setValue("Comb", forHTTPHeaderField: "X-Title")

        let body = ChatRequest(
            model: AIConfig.model,
            messages: [ChatMessage(role: "system", content: system),
                       ChatMessage(role: "user", content: user)],
            response_format: .init(type: "json_object"),
            max_tokens: maxTokens,
            temperature: AIConfig.temperature)
        req.httpBody = try JSONEncoder().encode(body)

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            throw AIError.badResponse
        }
        guard let http = response as? HTTPURLResponse else { throw AIError.badResponse }
        guard (200..<300).contains(http.statusCode) else { throw AIError.http(http.statusCode) }

        let envelope: ChatResponse
        do {
            envelope = try JSONDecoder().decode(ChatResponse.self, from: data)
        } catch {
            throw AIError.decoding
        }
        guard let content = envelope.choices.first?.message?.content,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AIError.badResponse
        }
        return content
    }

    private func decodeContent<R: Decodable>(_ content: String) throws -> R {
        for candidate in Self.jsonCandidates(from: content) {
            if let data = candidate.data(using: .utf8),
               let decoded = try? JSONDecoder().decode(R.self, from: data) {
                return decoded
            }
        }
        throw AIError.decoding
    }

    private static func jsonCandidates(from content: String) -> [String] {
        var out: [String] = []
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        out.append(trimmed)
        if trimmed.hasPrefix("```") {
            var s = trimmed
            if let firstNewline = s.firstIndex(of: "\n") { s = String(s[s.index(after: firstNewline)...]) }
            if let fence = s.range(of: "```", options: .backwards) { s = String(s[..<fence.lowerBound]) }
            out.append(s.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        if let open = trimmed.firstIndex(of: "{"), let close = trimmed.lastIndex(of: "}"), open < close {
            out.append(String(trimmed[open...close]))
        }
        return out
    }
}

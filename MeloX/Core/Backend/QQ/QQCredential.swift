import Foundation

/// QQ 音乐登录凭证。
///
/// 字段与 `QQMusicApi/qqmusic_api/models/request.py` 的 `Credential` 对齐，
/// 但使用 Swift 的 camelCase 命名。凭证按当前产品选择以明文 JSON 保存。
nonisolated struct QQCredential: Codable, Equatable, Sendable {
    var musicID: Int = 0
    var musicKey: String = ""
    var refreshKey: String = ""
    var refreshToken: String = ""
    var openID: String = ""
    var accessToken: String = ""
    var unionID: String = ""
    var strMusicID: String = ""
    var encryptUIN: String = ""
    var loginType: Int = 0
    var expiredAt: Int = 0
    var musicKeyCreateTime: Int = 0
    var keyExpiresIn: Int = 0
    var nickName: String = ""
    var avatarURL: String = ""

    enum CodingKeys: String, CodingKey {
        case musicID = "musicid"
        case musicKey = "musickey"
        case refreshKey = "refresh_key"
        case refreshToken = "refresh_token"
        case openID = "openid"
        case accessToken = "access_token"
        case unionID = "unionid"
        case strMusicID = "str_musicid"
        case encryptUIN = "encryptUin"
        case loginType = "loginType"
        case expiredAt = "expired_at"
        case musicKeyCreateTime = "musickeyCreateTime"
        case keyExpiresIn = "keyExpiresIn"
        case nickName = "nickName"
        case avatarURL = "avatarURL"
    }

    static let empty = QQCredential()


    var isValid: Bool {
        musicID > 0 && !musicKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var isExpired: Bool {
        isExpired(at: Date())
    }

    func isExpired(at date: Date) -> Bool {
        let now = Int(date.timeIntervalSince1970)
        if expiredAt > 0 {
            let expiry = expiredAt > 10_000_000_000 ? expiredAt / 1_000 : expiredAt
            if now >= expiry { return true }
        }
        guard musicKeyCreateTime > 0, keyExpiresIn > 0 else { return false }
        let expiry = musicKeyCreateTime.addingReportingOverflow(keyExpiresIn)
        return !expiry.overflow && now >= expiry.partialValue
    }

    /// QQ 的 musickey 通常只有 3 天有效期，靠 refresh_key 续期。留出
    /// 提前量在到期前续期：等到过期再续，会话可能已经被服务器判死，
    /// 续出来的是一个没有账号身份的空会话。
    static let renewalMargin: TimeInterval = 12 * 60 * 60

    /// 最近一次知道的实际到期时间（取 musickey 与登录会话中较早者）。
    func secondsUntilExpiry(at date: Date = Date()) -> TimeInterval? {
        var earliest: Double?
        if expiredAt > 0 {
            let raw = Double(expiredAt) / (expiredAt > 10_000_000_000 ? 1_000 : 1)
            earliest = raw
        }
        if musicKeyCreateTime > 0, keyExpiresIn > 0 {
            let created = Double(musicKeyCreateTime)
                / (musicKeyCreateTime > 10_000_000_000 ? 1_000 : 1)
            let keyExpiry = created + Double(keyExpiresIn)
            earliest = min(earliest ?? keyExpiry, keyExpiry)
        }
        return earliest.map { $0 - date.timeIntervalSince1970 }
    }

    var needsProactiveRenewal: Bool {
        needsProactiveRenewal(at: Date())
    }

    func needsProactiveRenewal(at date: Date) -> Bool {
        if isExpired(at: date) { return true }
        guard let remaining = secondsUntilExpiry(at: date) else { return false }
        return remaining <= Self.renewalMargin
    }

    /// 续期响应可能只带新 key，缺少昵称、头像或后续续期要用的字段。
    /// 同一账号的续期结果与旧凭据合并，避免刷新一次丢一次信息。
    func mergingMissingFields(from previous: QQCredential) -> QQCredential {
        guard musicID == previous.musicID else { return self }
        var merged = self
        if merged.refreshKey.isEmpty { merged.refreshKey = previous.refreshKey }
        if merged.refreshToken.isEmpty { merged.refreshToken = previous.refreshToken }
        if merged.openID.isEmpty { merged.openID = previous.openID }
        if merged.accessToken.isEmpty { merged.accessToken = previous.accessToken }
        if merged.unionID.isEmpty { merged.unionID = previous.unionID }
        if merged.strMusicID.isEmpty { merged.strMusicID = previous.strMusicID }
        if merged.encryptUIN.isEmpty { merged.encryptUIN = previous.encryptUIN }
        if merged.nickName.isEmpty { merged.nickName = previous.nickName }
        if merged.avatarURL.isEmpty { merged.avatarURL = previous.avatarURL }
        if merged.loginType == 0 { merged.loginType = previous.loginType }
        return merged
    }

    /// A credential renewal changes the key, not the listener's identity.
    var accountScopeID: String {
        guard isValid else { return "" }
        return "qq:\(musicID)"
    }

    var maskedMusicKey: String {
        guard musicKey.count > 8 else { return musicKey.isEmpty ? "" : "••••" }
        return "\(musicKey.prefix(4))••••\(musicKey.suffix(4))"
    }

    mutating func clear() {
        self = .empty
    }
}

extension QQCredential {
    /// 宽松解码：旧版本保存的 JSON 缺少后来新增的字段（例如 unionid、
    /// str_musicid）时，合成解码会整体失败，把凭据当成不存在，界面就
    /// 显示成“需要登录”。逐字段 `decodeIfPresent`，缺什么用什么默认值。
    /// 放在扩展里，保留结构体的成员逐一初始化器。
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        musicID = try container.decodeIfPresent(Int.self, forKey: .musicID) ?? 0
        musicKey = try container.decodeIfPresent(String.self, forKey: .musicKey) ?? ""
        refreshKey = try container.decodeIfPresent(String.self, forKey: .refreshKey) ?? ""
        refreshToken = try container.decodeIfPresent(String.self, forKey: .refreshToken) ?? ""
        openID = try container.decodeIfPresent(String.self, forKey: .openID) ?? ""
        accessToken = try container.decodeIfPresent(String.self, forKey: .accessToken) ?? ""
        unionID = try container.decodeIfPresent(String.self, forKey: .unionID) ?? ""
        strMusicID = try container.decodeIfPresent(String.self, forKey: .strMusicID) ?? ""
        encryptUIN = try container.decodeIfPresent(String.self, forKey: .encryptUIN) ?? ""
        loginType = try container.decodeIfPresent(Int.self, forKey: .loginType) ?? 0
        expiredAt = try container.decodeIfPresent(Int.self, forKey: .expiredAt) ?? 0
        musicKeyCreateTime = try container.decodeIfPresent(
            Int.self,
            forKey: .musicKeyCreateTime
        ) ?? 0
        keyExpiresIn = try container.decodeIfPresent(Int.self, forKey: .keyExpiresIn) ?? 0
        nickName = try container.decodeIfPresent(String.self, forKey: .nickName) ?? ""
        avatarURL = try container.decodeIfPresent(String.self, forKey: .avatarURL) ?? ""
    }
}

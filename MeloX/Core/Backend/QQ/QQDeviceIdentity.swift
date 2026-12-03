import Foundation

/// QQ 登录与接口共用的设备标识。
///
/// 参考实现的 Device 是跨启动持久的：同一会话的读取、续期都带同一个
/// GUID / QIMEI。此前每次启动和每次登录请求都临时生成，刷新出来的
/// 会话容易与登录时的设备对不上。这里统一生成一次并保存。
nonisolated enum QQDeviceIdentity {
    static func makeGUID() -> String {
        UUID().uuidString
            .replacingOccurrences(of: "-", with: "")
            .lowercased()
    }

    static func makeQIMEI36() -> String {
        let base = makeGUID()
        let suffix = String(
            format: "%04x",
            UInt16.random(in: 0...UInt16.max)
        )
        return String((base + suffix).prefix(36))
    }
}

import Foundation

extension NeteaseAPI {
    func withQQAccountRead<Value>(
        _ operation: @MainActor (QQMusicClient) async throws -> Value
    ) async throws -> Value {
        try await qqAccountReads.read(
            currentCredential: { settings.qqCredential },
            refresh: { [qqLoginService] in try await qqLoginService.refresh($0) },
            saveCredential: { acceptRenewedQQCredential($0) },
            validateSession: { [qq] credential in
                try await qq.replacingCredential(credential)
                    .accountSessionIsAuthenticated()
            },
            operation: { credential in
                try await operation(qq.replacingCredential(credential))
            }
        )
    }

    func renewQQAccount() async throws {
        _ = try await qqAccountReads.renew(
            currentCredential: { settings.qqCredential },
            refresh: { [qqLoginService] in try await qqLoginService.refresh($0) },
            saveCredential: { acceptRenewedQQCredential($0) },
            validateSession: { [qq] credential in
                try await qq.replacingCredential(credential)
                    .accountSessionIsAuthenticated()
            }
        )
    }

    /// 每次启动只校验一次：会话可能被服务器端提前作废，而接口对
    /// 作废会话仍可能返回空列表（没有错误码）。校验失败时改为提示
    /// 重新登录，而不是展示一个空音乐库。
    func verifyQQAccountSessionOncePerLaunch() async {
        guard !didVerifyQQAccountSession else { return }
        didVerifyQQAccountSession = true
        let credential = settings.qqCredential
        guard credential.isValid, !credential.needsProactiveRenewal else { return }
        guard let authenticated = try? await qq
            .replacingCredential(credential)
            .accountSessionIsAuthenticated() else { return }
        if !authenticated {
            rigTrace("qq", "session hollow; asking to sign in again")
            qqAccountReads.markRequiresRelogin()
        }
    }
}

"""Offline checks for the QQ song search endpoint switch."""

from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCES = [
    "MeloX/Core/Backend/QQ/QQMusicClient.swift",
    "MeloX/Core/Backend/QQ/QQCredential.swift",
    "MeloX/Core/Backend/QQ/QQDeviceIdentity.swift",
    "MeloX/Core/Backend/QQ/QQMusicError.swift",
    "MeloX/Core/Backend/QQ/QQMusicSearchModels.swift",
    "MeloX/Core/Backend/QQ/QQMusicDetailModels.swift",
    "MeloX/Core/Backend/QQ/QQMusicCommentModels.swift",
    "MeloX/Core/Backend/QQ/QQMusicMVModels.swift",
    "MeloX/Core/Models/Music/SongAudioAvailability.swift",
    "MeloX/Core/Settings/Playback/MusicQuality.swift",
]
STUBS = r'''
import Foundation

nonisolated enum L10n {
    static func string(_ key: String) -> String { key }
    static func format(_ key: String, _ values: CVarArg...) -> String { key }
    static func joined(_ values: [String], separatorKey: String) -> String { values.joined(separator: ", ") }
}

@inline(__always)
func rigTrace(_ scope: String, _ message: @autoclosure () -> String) {}

final class SearchFixture: @unchecked Sendable {
    private let lock = NSLock()
    private var url: URL?
    func record(_ url: URL) { lock.withLock { self.url = url } }
    var requestedURL: URL? { lock.withLock { url } }
}

final class SearchURLProtocol: URLProtocol, @unchecked Sendable {
    static let fixture = SearchFixture()
    static let body = """
    {"code":0,"data":{"keyword":"周杰伦","song":{"curnum":1,"curpage":1,"totalnum":1,
      "list":[{"songid":718475,"songmid":"0027oMO61wWi55","songname":"发如雪",
        "singer":[{"id":4558,"mid":"0025b9Iy2wHmrZ","name":"周杰伦"}],
        "albumid":10204,"albummid":"0024bjiL2aocxT","albumname":"十一月的萧邦",
        "interval":299,"size128":4913252,"size320":12200000,"sizeflac":35000000}]}}}
    """.data(using: .utf8)!

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        if let url = request.url { Self.fixture.record(url) }
        let response = HTTPURLResponse(url: request.url!, statusCode: 200,
                                       httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.body)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

func fixtureClient() -> QQMusicClient {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [SearchURLProtocol.self]
    let credential = QQCredential(musicID: 123, musicKey: "fixture-key", encryptUIN: "fixture-euin")
    return QQMusicClient(session: URLSession(configuration: configuration), credential: credential)
}
'''
HARNESS = r'''
import Foundation

@main struct Harness {
    static func main() async throws {
        let client = fixtureClient()
        let result = try await client.search(query: "周杰伦", kind: .songs, limit: 5)
        let songs = result.songs ?? []
        precondition(songs.count == 1, "expected one song")
        let song = songs[0]
        precondition(song.id == 718_475 && song.mid == "0027oMO61wWi55")
        precondition(song.name == "发如雪")
        precondition(song.artists.first?.name == "周杰伦")
        precondition(song.durationSeconds == 299)

        let url = SearchURLProtocol.fixture.requestedURL
        precondition(url?.host == "c.y.qq.com", "search should hit c.y.qq.com")
        precondition(url?.path.hasSuffix("search_for_qq_cp") == true, "legacy client_search_cp is dead")
        let query = URLComponents(url: url!, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "w" }?.value
        precondition(query == "周杰伦")

        print("QQ song search uses search_for_qq_cp and parses the legacy item shape")
    }
}
'''


class QQSearchChecks(unittest.TestCase):
    def test_search(self):
        with tempfile.TemporaryDirectory(prefix="melox-qq-search-") as directory:
            directory = Path(directory)
            stub = directory / "Stubs.swift"
            main = directory / "Harness.swift"
            executable = directory / "checks"
            stub.write_text(STUBS)
            main.write_text(HARNESS)
            subprocess.run(["swiftc", "-swift-version", "6", "-parse-as-library", *[str(ROOT / p) for p in SOURCES], str(stub), str(main), "-o", str(executable)], check=True, cwd=ROOT)
            subprocess.run([str(executable)], check=True, cwd=ROOT, timeout=30)


if __name__ == "__main__":
    unittest.main()

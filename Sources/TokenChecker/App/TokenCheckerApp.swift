import SwiftUI
import AppKit

@main
struct TokenCheckerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

/// アプリ終了時に子プロセス (`codex app-server`) を確実に terminate するためのデリゲート。
/// 「終了」ボタンも `NSApplication.shared.terminate(nil)` 経由でここを通る。
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItemController: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItemController = StatusItemController()
    }

    nonisolated func applicationWillTerminate(_ notification: Notification) {
        // applicationWillTerminate は AppKit がメインスレッドから呼ぶ前提のため
        // MainActor.assumeIsolated で MainActor isolated な controller から shutdown handler を取り出す。
        // semaphore.wait でメインスレッドをブロックするため、Task.detached で別スレッドに逃がす。
        // handler 本体は providers だけをキャプチャした @Sendable クロージャで、
        // CodexAppServerClient (actor) のメソッドを await するだけ — MainActor ホップ不要なのでデッドロックしない。
        let handler = MainActor.assumeIsolated { statusItemController?.shutdownHandler() }
        guard let handler else { return }
        let semaphore = DispatchSemaphore(value: 0)
        Task.detached {
            await handler()
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 2.0)
    }
}

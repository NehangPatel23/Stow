import AppKit
import SwiftUI

@MainActor
final class LaunchController: NSObject {
    private let model: AppModel
    private let window: NSWindow
    private let state = LaunchState()
    var onFinished: (() -> Void)?

    init(model: AppModel) {
        self.model = model
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 320),
            styleMask: [.titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.standardWindowButton(.closeButton)?.isHidden = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        let root = LaunchRootView(model: model, state: state) { [weak self] in
            self?.finish()
        }
        let host = NSHostingView(rootView: root)
        host.sizingOptions = []
        host.frame = window.contentView?.bounds ?? .zero
        host.autoresizingMask = [.width, .height]
        window.contentView = host
    }

    func start() {
        window.center()
        window.alphaValue = 0
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.28
            window.animator().alphaValue = 1
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) { [weak self] in
            MainActor.assumeIsolated {
                self?.advance()
            }
        }
    }

    private func advance() {
        if model.showingFirstRun {
            state.phase = .onboarding
            resize(to: NSSize(width: 480, height: 560))
        } else {
            finish()
        }
    }

    private func resize(to size: NSSize) {
        var frame = window.frame
        frame.origin.x -= (size.width - frame.width) / 2
        frame.origin.y -= (size.height - frame.height) / 2
        frame.size = size
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.32
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            window.animator().setFrame(frame, display: true)
        }
    }

    private func finish() {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.45
            window.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                self?.window.orderOut(nil)
                self?.onFinished?()
            }
        })
    }
}

@MainActor
@Observable
final class LaunchState {
    var phase: LaunchPhase = .splash
}

enum LaunchPhase: Equatable {
    case splash
    case onboarding
}

struct LaunchRootView: View {
    @Bindable var model: AppModel
    @Bindable var state: LaunchState
    var onFinished: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let theme = Theme(scheme: scheme)
        ZStack {
            theme.atmosphere
            switch state.phase {
            case .splash:
                SplashView(theme: theme)
                    .transition(.opacity)
            case .onboarding:
                OnboardingView(model: model, theme: theme, onFinished: onFinished)
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .opacity
                    ))
            }
        }
        .animation(Theme.toastMotion, value: state.phase)
    }
}

private struct SplashView: View {
    var theme: Theme
    @State private var appear = false
    @State private var progress: CGFloat = 0.12

    var body: some View {
        VStack(spacing: 16) {
            AppIconMark(size: 84)
                .scaleEffect(appear ? 1 : 0.86)
                .opacity(appear ? 1 : 0)
            VStack(spacing: 4) {
                Text("Stow")
                    .font(theme.brandFont(size: 28))
                    .tracking(-0.4)
                Text("History stays on this Mac.")
                    .font(theme.bodyFont(size: 13))
                    .foregroundStyle(theme.secondary)
            }
            .opacity(appear ? 1 : 0)
            .offset(y: appear ? 0 : 8)
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(theme.chip)
                .frame(width: 120, height: 4)
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(theme.accent)
                        .frame(width: 120 * progress, height: 4)
                }
                .opacity(appear ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 1.05, dampingFraction: 0.86)) {
                appear = true
            }
            withAnimation(.easeInOut(duration: 2.4)) {
                progress = 1
            }
        }
    }
}

private struct OnboardingView: View {
    @Bindable var model: AppModel
    var theme: Theme
    var onFinished: () -> Void
    @State private var step = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                AppIconMark(size: 28)
                Spacer()
                Text("\(step + 1) of \(pages.count)")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(theme.secondary)
            }
            .padding(.bottom, 22)
            ZStack(alignment: .topLeading) {
                page(pages[step])
                    .id(step)
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .move(edge: .leading).combined(with: .opacity)
                    ))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .animation(Theme.panelMotion, value: step)
            HStack(spacing: 6) {
                ForEach(pages.indices, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(index == step ? theme.accent : theme.chip)
                        .frame(width: index == step ? 18 : 6, height: 6)
                        .animation(Theme.selectMotion, value: step)
                }
            }
            .padding(.bottom, 16)
            HStack(spacing: 8) {
                if step > 0 {
                    Button("Back") { step -= 1 }
                        .buttonStyle(.bordered)
                }
                Spacer()
                if step == pages.count - 1 {
                    Button("Open Accessibility Settings") { AccessibilityClient.openSettings() }
                    Button("Continue") { complete() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Continue") { step += 1 }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(28)
    }

    private func complete() {
        model.finishFirstRun()
        onFinished()
    }

    private var pages: [OnboardingPage] {
        [
            OnboardingPage(
                symbol: "lock.shield",
                title: "History stays on this Mac.",
                message: "Stow keeps what you copy in a private library on this computer. There is no account, and nothing is sent anywhere."
            ),
            OnboardingPage(
                symbol: "keyboard",
                title: "Open it with \(model.activeHotkeyLabel).",
                message: "The menu bar shows recent clips. The shortcut opens the quick panel beside the pointer. More clips… opens the full library."
            ),
            OnboardingPage(
                symbol: "return",
                title: "Return copies. Option-Return pastes.",
                message: "Paste goes back into the app you were using. Shift-Option-Return pastes plain text. Snippets and named slots (⌃⌥1–5) stay useful after you clear history."
            ),
            OnboardingPage(
                symbol: "slider.horizontal.3",
                title: "Settings when you need them.",
                message: "Trust covers Touch ID, short-code expiry, ignore patterns, and large copies — all optional. Storage can expire old clips. Folder sync stays off until you choose a folder and passphrase."
            ),
            OnboardingPage(
                symbol: "hand.raised",
                title: "Pasting needs Accessibility.",
                message: "macOS asks for that permission so Stow can type the clip back. Password-manager copies are ignored. A private key, card number, or token is skipped until you keep it."
            ),
        ]
    }

    private func page(_ page: OnboardingPage) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: page.symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(theme.accent)
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.chipActive))
            Text(page.title)
                .font(theme.brandFont(size: 26))
                .tracking(-0.3)
                .fixedSize(horizontal: false, vertical: true)
            Text(page.message)
                .font(.system(size: 14))
                .foregroundStyle(theme.secondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct OnboardingPage {
    var symbol: String
    var title: String
    var message: String
}

@MainActor
final class AboutWindowController {
    static let shared = AboutWindowController()

    private var window: NSWindow?

    func show() {
        if let window, window.isVisible {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }

        let host = NSHostingView(rootView: AboutView())
        host.sizingOptions = [.intrinsicContentSize]
        // Sized to content so credits fit without scrolling.
        let fitted = host.fittingSize
        let size = NSSize(width: 440, height: max(fitted.height, 480))

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "About Stow"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.contentView = host
        window.setContentSize(size)
        window.center()
        window.alphaValue = 0
        self.window = window

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            window.animator().alphaValue = 1
        }
    }
}

private struct AboutView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL
    @State private var appear = false

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
    }

    private var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }

    private var copyright: String {
        Bundle.main.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String
            ?? "Copyright © 2026 Nehang Patel. All rights reserved."
    }

    var body: some View {
        let theme = Theme(scheme: scheme)
        VStack(spacing: 18) {
            AppIconMark(size: 96)
                .scaleEffect(appear ? 1 : 0.92)
                .opacity(appear ? 1 : 0)

            VStack(spacing: 6) {
                Text("Stow")
                    .font(.system(size: 32, weight: .semibold, design: .rounded))
                Text("Version \(version) (\(build))")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(theme.secondary)
            }
            .opacity(appear ? 1 : 0)
            .offset(y: appear ? 0 : 6)

            Text("On-device clipboard history for macOS,\nready in a keystroke.")
                .font(.system(size: 14, weight: .medium))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(appear ? 1 : 0)

            VStack(spacing: 8) {
                Text("History stays on this Mac — no account required.")
                Text("Password-manager copies are never stored.")
                Text("⌘⇧C opens the quick panel; the menu bar keeps\nrecent clips a click away.")
            }
            .font(.system(size: 13))
            .foregroundStyle(theme.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .opacity(appear ? 1 : 0)

            VStack(spacing: 6) {
                Text("Nehang Patel · University of Southern California")
                    .font(.system(size: 13, weight: .medium))
                Button("github.com/NehangPatel23/Stow") {
                    if let url = URL(string: "https://github.com/NehangPatel23/Stow") {
                        openURL(url)
                    }
                }
                .buttonStyle(.plain)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.accent)
                .underline(true, color: theme.accent.opacity(0.45))
            }
            .padding(.top, 4)
            .opacity(appear ? 1 : 0)

            Text(copyright)
                .font(.system(size: 11))
                .foregroundStyle(theme.secondary.opacity(0.85))
                .multilineTextAlignment(.center)
                .padding(.top, 8)
                .opacity(appear ? 1 : 0)
        }
        .padding(.horizontal, 36)
        .padding(.top, 36)
        .padding(.bottom, 32)
        .frame(width: 440)
        .background(theme.background)
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.86)) {
                appear = true
            }
        }
    }
}

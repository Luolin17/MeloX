import SwiftUI
import UIKit

/// Emulates iOS 26's floating Liquid Glass surface on iOS 18 using ultra-thin material,
/// a directional specular highlight rim, and soft ambient elevation.
struct LegacyGlassSurfaceModifier<S: InsettableShape>: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let shape: S

    func body(content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: shape)
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(colorScheme == .dark ? 0.28 : 0.70),
                            Color.white.opacity(colorScheme == .dark ? 0.06 : 0.14),
                            Color.white.opacity(colorScheme == .dark ? 0.16 : 0.28),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.75
                )
            }
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.36 : 0.12),
                radius: 14,
                y: 6
            )
    }
}

extension View {
    func legacyGlassSurface<S: InsettableShape>(in shape: S) -> some View {
        modifier(LegacyGlassSurfaceModifier(shape: shape))
    }
}

/// Emulated Liquid Glass floating tab bar for iOS 18 compact width (iPhone),
/// supporting a detached circular search button and scroll-down auto-minimization
/// into a single-row compact dock paired with the inline mini player.
struct LegacyFloatingGlassTabBar<MiniPlayerContent: View>: View {
    @Environment(\.accessibilityReduceMotion) private var accessibilityReduceMotion
    @Environment(\.colorScheme) private var colorScheme

    let tabs: [AppTab]
    let selectedTab: AppTab
    let isMinimized: Bool
    let hasMiniPlayer: Bool
    let onSelectTab: (AppTab) -> Void
    let onExpand: () -> Void
    @ViewBuilder let miniPlayer: () -> MiniPlayerContent

    @Namespace private var highlightNamespace

    private var primaryTabs: [AppTab] {
        tabs.filter { $0 != .search }
    }

    private var hasSearchTab: Bool {
        tabs.contains(.search)
    }

    var body: some View {
        Group {
            if isMinimized {
                minimizedDock
            } else {
                expandedDock
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
        .sensoryFeedback(.selection, trigger: selectedTab)
        .animation(
            accessibilityReduceMotion ? nil : .snappy(duration: 0.32, extraBounce: 0.05),
            value: isMinimized
        )
        .animation(
            accessibilityReduceMotion ? nil : .snappy(duration: 0.26, extraBounce: 0.04),
            value: selectedTab
        )
    }

    private var expandedDock: some View {
        VStack(spacing: 8) {
            if hasMiniPlayer {
                miniPlayer()
                    .legacyGlassSurface(
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                    )
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            HStack(spacing: 10) {
                if !primaryTabs.isEmpty {
                    HStack(spacing: 2) {
                        ForEach(primaryTabs) { tab in
                            tabButton(for: tab)
                        }
                    }
                    .padding(4)
                    .frame(maxWidth: .infinity)
                    .legacyGlassSurface(in: Capsule())
                }

                if hasSearchTab {
                    searchButton(size: 56)
                }
            }
        }
    }

    private var minimizedDock: some View {
        HStack(spacing: 10) {
            Button(action: onExpand) {
                Image(systemName: selectedTab.systemImage)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.red)
                    .frame(width: 52, height: 52)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .legacyGlassSurface(in: Circle())
            .accessibilityLabel(selectedTab.title)

            if hasMiniPlayer {
                miniPlayer()
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 52)
                    .legacyGlassSurface(in: Capsule())
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else if hasSearchTab {
                Spacer(minLength: 0)
                searchButton(size: 52)
            } else {
                Spacer(minLength: 0)
            }
        }
    }

    private func tabButton(for tab: AppTab) -> some View {
        let isSelected = selectedTab == tab

        return Button {
            onSelectTab(tab)
        } label: {
            VStack(spacing: 2) {
                Image(systemName: tab.systemImage)
                    .font(.system(size: 18, weight: isSelected ? .semibold : .medium))
                    .symbolVariant(isSelected ? .fill : .none)

                Text(tab.title)
                    .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isSelected ? AnyShapeStyle(.red) : AnyShapeStyle(.primary.opacity(0.78)))
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background {
                if isSelected {
                    Capsule()
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.09))
                        .matchedGeometryEffect(id: "legacy-tab-highlight", in: highlightNamespace)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func searchButton(size: CGFloat) -> some View {
        let isSelected = selectedTab == .search

        return Button {
            onSelectTab(.search)
        } label: {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(isSelected ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .legacyGlassSurface(in: Circle())
        .accessibilityLabel(AppTab.search.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Non-blocking window-level pan observer that detects vertical scroll direction across
/// all child ScrollViews and Lists without modifying individual feature screens.
struct LegacyScrollDirectionObserver: UIViewRepresentable {
    let isEnabled: Bool
    let onMinimizeChange: (Bool) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(isEnabled: isEnabled, onMinimizeChange: onMinimizeChange)
    }

    func makeUIView(context: Context) -> ObserverHostView {
        let view = ObserverHostView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        view.onWindowChange = { window in
            context.coordinator.attach(to: window)
        }
        return view
    }

    func updateUIView(_ uiView: ObserverHostView, context: Context) {
        context.coordinator.isEnabled = isEnabled
        context.coordinator.onMinimizeChange = onMinimizeChange
        context.coordinator.attach(to: uiView.window)
    }

    static func dismantleUIView(_ uiView: ObserverHostView, coordinator: Coordinator) {
        coordinator.detach()
    }

    final class ObserverHostView: UIView {
        var onWindowChange: ((UIWindow?) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            onWindowChange?(window)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var isEnabled: Bool
        var onMinimizeChange: (Bool) -> Void

        private weak var attachedWindow: UIWindow?
        private var panGesture: UIPanGestureRecognizer?
        private var anchorY: CGFloat = 0
        private var ignoreCurrentDrag = false

        init(isEnabled: Bool, onMinimizeChange: @escaping (Bool) -> Void) {
            self.isEnabled = isEnabled
            self.onMinimizeChange = onMinimizeChange
        }

        func attach(to window: UIWindow?) {
            guard attachedWindow !== window else { return }
            detach()
            guard let window else { return }

            let gesture = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
            gesture.cancelsTouchesInView = false
            gesture.delaysTouchesBegan = false
            gesture.delaysTouchesEnded = false
            gesture.delegate = self
            window.addGestureRecognizer(gesture)
            attachedWindow = window
            panGesture = gesture
        }

        func detach() {
            if let window = attachedWindow, let gesture = panGesture {
                window.removeGestureRecognizer(gesture)
            }
            attachedWindow = nil
            panGesture = nil
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }

        @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
            guard isEnabled,
                  let window = gesture.view as? UIWindow,
                  window.rootViewController?.presentedViewController == nil else {
                return
            }

            let translation = gesture.translation(in: window)
            switch gesture.state {
            case .began:
                let startY = gesture.location(in: window).y
                // Ignore drags originating inside the bottom floating dock itself.
                ignoreCurrentDrag = startY > window.bounds.height - 150
                anchorY = translation.y

            case .changed:
                guard !ignoreCurrentDrag else { return }
                let deltaY = translation.y - anchorY
                guard abs(deltaY) > abs(translation.x) * 1.4 || abs(translation.x) < 12 else {
                    return
                }
                if deltaY < -28 {
                    anchorY = translation.y
                    onMinimizeChange(true)
                } else if deltaY > 20 {
                    anchorY = translation.y
                    onMinimizeChange(false)
                }

            case .ended, .cancelled, .failed:
                ignoreCurrentDrag = false
                anchorY = 0

            default:
                break
            }
        }
    }
}

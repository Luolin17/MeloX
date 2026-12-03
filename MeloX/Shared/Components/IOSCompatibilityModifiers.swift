import SwiftUI

/// Wraps iOS 26+ `GlassEffectContainer` while remaining a zero-overhead pass-through on iOS 18.
struct AdaptiveGlassEffectContainer<Content: View>: View {
    let spacing: CGFloat?
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        if #available(iOS 26.0, *) {
            if let spacing {
                GlassEffectContainer(spacing: spacing) {
                    content()
                }
            } else {
                GlassEffectContainer {
                    content()
                }
            }
        } else {
            content()
        }
    }
}

extension View {
    /// Applies `.glass` / `.glassProminent` on iOS 26+, falling back to `.bordered` / `.borderedProminent` on iOS 18.
    @ViewBuilder
    func adaptiveGlassButtonStyle(prominent: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            if prominent {
                buttonStyle(.glassProminent)
            } else {
                buttonStyle(.glass)
            }
        } else {
            if prominent {
                buttonStyle(.borderedProminent)
            } else {
                buttonStyle(.bordered)
            }
        }
    }

    /// Applies interactive clear Liquid Glass on iOS 26+, falling back to frosted material + hairline border on iOS 18.
    @ViewBuilder
    func adaptiveClearInteractiveGlass<S: InsettableShape>(in shape: S) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.clear.interactive(), in: shape)
        } else {
            background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
        }
    }

    /// Hides the slider thumb on iOS 26+; preserves the standard slider appearance on iOS 18.
    @ViewBuilder
    func adaptiveHiddenSliderThumb() -> some View {
        if #available(iOS 26.0, *) {
            sliderThumbVisibility(.hidden)
        } else {
            self
        }
    }

    /// Applies tab bar scroll minimization on iOS 26+; no-op on iOS 18.
    @ViewBuilder
    func adaptiveTabBarMinimizeBehavior(usesTabletNavigation: Bool) -> some View {
        if #available(iOS 26.0, *) {
            tabBarMinimizeBehavior(usesTabletNavigation ? .never : .onScrollDown)
        } else {
            self
        }
    }
}

extension ToolbarContent {
    /// Applies `.sharedBackgroundVisibility(_:)` on iOS 26+; no-op on iOS 18.
    @ToolbarContentBuilder
    func adaptiveSharedBackgroundVisibility(_ visibility: Visibility) -> some ToolbarContent {
        if #available(iOS 26.0, *) {
            sharedBackgroundVisibility(visibility)
        } else {
            self
        }
    }
}

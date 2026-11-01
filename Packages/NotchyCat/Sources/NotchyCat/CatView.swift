import SwiftUI

/// Chat à placer dans la notch fermée. Hauteur fixée par `height`, largeur déduite du ratio du sprite.
public struct CatView: View {
    @ObservedObject private var animator: CatAnimator
    private let height: CGFloat
    private let tint: Color

    public init(animator: CatAnimator, height: CGFloat = 16, tint: Color = .white) {
        self.animator = animator
        self.height = height
        self.tint = tint
    }

    public var body: some View {
        Image(decorative: animator.frame.image, scale: 1)
            .renderingMode(.template)
            .interpolation(.none)
            .resizable()
            .aspectRatio(CGFloat(CatSprites.gridWidth) / CGFloat(CatSprites.gridHeight), contentMode: .fit)
            .foregroundStyle(tint)
            .frame(height: height)
            .accessibilityHidden(true)
    }
}

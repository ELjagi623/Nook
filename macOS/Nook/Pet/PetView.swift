import AppKit
import SwiftUI

struct PetView: View {
    @ObservedObject var animator: PetAnimator

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if let previous = animator.previousSprite {
                    spriteLayer(previous, in: geometry.size)
                        .opacity(1 - animator.transitionProgress)
                }
                spriteLayer(animator.sprite, in: geometry.size)
                    .opacity(animator.transitionProgress)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .background(Color.clear)
    }

    private func spriteLayer(_ sprite: PetSprite, in container: CGSize) -> some View {
        let layout = PetSpriteLayout(
            container: container,
            imageSize: sprite.image?.size ?? CGSize(width: 1, height: 1),
            footBaseline: sprite.footBaseline,
            poseScale: sprite.scale, offsetX: sprite.offsetX, offsetY: sprite.offsetY,
            wallMounted: animator.wallRotation != 0, alphaBounds:sprite.alphaBounds
        )
        let anchor = UnitPoint(x: layout.anchor.x, y: layout.anchor.y)
        return Group {
            if let image = sprite.image {
                Image(nsImage: image)
                    .resizable()
                    .renderingMode(.original)
                    .scaledToFit()
            } else {
                Image(systemName: "pawprint.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.black)
            }
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .scaleEffect(x: animator.pose.scaleX * animator.mirrorScale(for: sprite), y: animator.pose.scaleY, anchor: anchor)
        .rotationEffect(.degrees(animator.pose.rotation + animator.wallRotation), anchor: anchor)
        .offset(y: animator.pose.offsetY)
        .position(layout.center)
        .accessibilityLabel("桌宠")
    }
}

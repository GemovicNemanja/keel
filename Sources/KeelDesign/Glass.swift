import KeelDesignConfig
import SwiftUI

/// What a glass surface's tint lies over (`spec/design/README.md` section 7.4).
enum GlassMaterial: Equatable, Sendable {
  /// The material of the system's panel that holds the surface, the menu bar's own: it draws the
  /// panel's material, corner, edge and shadow, and Keel lays only the tint over it.
  case host
  /// A fixed backdrop, blurred and saturated, for offscreen drawing, which has no desktop.
  case backdrop
}

/// How one glass surface is drawn.
enum GlassDrawing: Equatable, Sendable {
  case solid
  case glass(GlassMaterial)
}

/// The settings the glass rule reads: the system's, unless a test fixes them.
struct GlassConditions: Equatable, Sendable {
  var reduceTransparency = false
  var increaseContrast = false
  var material: GlassMaterial = .host
}

/// The system's settings fixed for a test or a snapshot; nil keeps the system's.
struct GlassOverrides: Equatable, Sendable {
  var reduceTransparency: Bool?
  var increaseContrast: Bool?
}

/// The glass rule (section 7.4): a surface is glass only when the design lists it and Reduce
/// Transparency is off. Increase Contrast draws the switch solid and leaves the panel glass, its
/// tint and border read from the contrast appearance.
enum GlassRule {
  static func drawing(
    _ surface: GlassSurface, surfaces: [GlassSurface], _ conditions: GlassConditions
  ) -> GlassDrawing {
    guard surfaces.contains(surface), !conditions.reduceTransparency else { return .solid }
    if surface == .menuSwitch, conditions.increaseContrast { return .solid }
    return .glass(conditions.material)
  }

  /// What glass lies over: the backdrop where one stands in for the desktop, else the host's.
  static func material(backdrop: Bool) -> GlassMaterial {
    backdrop ? .backdrop : .host
  }

  /// Whether the menu panel draws its own corner, edge and shadow: only over a backdrop, since
  /// the system's panel shapes, edges and shadows itself.
  static func panelDrawsShape(_ conditions: GlassConditions) -> Bool {
    conditions.material == .backdrop
  }
}

/// A blurred backdrop laid out at `size` from the origin of the view that set it.
struct GlassBackdrop {
  let image: CGImage
  let size: CGSize
  static let space = "keel-glass-backdrop"
}

extension EnvironmentValues {
  @Entry var keelGlassBackdrop: GlassBackdrop? = nil
  @Entry var keelGlassOverrides = GlassOverrides()
  /// Set inside the menu panel, so its segmented switch follows the switch's glass rule.
  @Entry var keelInMenuPanel = false
}

extension View {
  /// Draws this view as a glass surface (`spec/design/README.md` section 7.4). In an app, the
  /// surface's tint lies over the material of the system's panel that holds it, the menu bar's
  /// own, which draws the panel's corner, edge and shadow, so that material must be left in place.
  /// Over a backdrop set with `keelGlassBackdrop(_:size:)` the tint lies over the backdrop, inside
  /// the panel's own corner, border, top light and shadow. A surface is solid when the design does
  /// not list it or Reduce Transparency is on; with Increase Contrast the panel takes the contrast
  /// appearance's tint and border, and the switch is solid. The menu panel makes a
  /// `KeelSegmentedSwitch` in it the menu's.
  public func keelGlass(_ surface: GlassSurface) -> some View {
    modifier(GlassModifier(surface: surface))
  }

  /// Puts `image`, a desktop already blurred and saturated by the design's `glass.backdrop-*`
  /// values, behind every glass surface in this view, laid out at `size` from this view's
  /// top-leading corner: offscreen drawing has no desktop for a system material to show.
  public func keelGlassBackdrop(_ image: CGImage, size: CGSize) -> some View {
    environment(\.keelGlassBackdrop, GlassBackdrop(image: image, size: size))
      .coordinateSpace(.named(GlassBackdrop.space))
  }
}

/// Reads the glass's settings and hands the drawing it resolves to its content.
struct GlassReader<Content: View>: View {
  let surface: GlassSurface
  @ViewBuilder let content: (GlassDrawing, GlassConditions, DesignTokens) -> Content
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.keelGlassBackdrop) private var backdrop
  @Environment(\.keelGlassOverrides) private var overrides
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    let conditions = GlassConditions(
      reduceTransparency: overrides.reduceTransparency ?? reduceTransparency,
      increaseContrast: overrides.increaseContrast ?? (contrast == .increased),
      material: GlassRule.material(backdrop: backdrop != nil))
    content(
      GlassRule.drawing(surface, surfaces: tokens.glass.surfaces, conditions), conditions, tokens)
  }
}

private struct GlassModifier: ViewModifier {
  let surface: GlassSurface

  func body(content: Content) -> some View {
    GlassReader(surface: surface) { drawing, conditions, tokens in
      switch surface {
      case .menuPanel:
        let panel = tokens.glass.menuPanel
        let shape = RoundedRectangle(cornerRadius: panel.radius, style: .continuous)
        let glass = drawing != .solid
        let marked = content.environment(\.keelInMenuPanel, true)
        let ground = GlassGround(
          drawing: drawing, tint: glass ? panel.fill : panel.solid.fill, shape: Rectangle())
        if GlassRule.panelDrawsShape(conditions) {
          marked
            .background { ground }
            .clipShape(shape)
            .overlay {
              GlassEdges(
                shape: shape, border: glass ? panel.border : panel.solid.border,
                light: glass ? panel.highlight : nil)
            }
            .background(OuterShadow(shadow: panel.shadow, shape: shape))
        } else {
          // The system's panel draws the material, the corner, the edge and the shadow.
          marked.background { ground }
        }
      case .menuSwitch:
        let look = SwitchLook(tokens, drawing: drawing, inMenuPanel: true)
        content
          .background { GlassGround(drawing: drawing, tint: look.track, shape: Capsule()) }
          .overlay {
            GlassEdges(shape: Capsule(), border: look.trackBorder, light: look.trackLight)
          }
      }
    }
  }
}

/// The ground of a glass surface: its tint over the backdrop, or over the host's material, or its
/// solid fill. A surface inside the menu panel lays only its tint over the panel's ground.
struct GlassGround<S: InsettableShape>: View {
  let drawing: GlassDrawing
  let tint: DesignColor
  let shape: S
  @Environment(\.keelGlassBackdrop) private var backdrop
  @Environment(\.keelInMenuPanel) private var inMenuPanel

  var body: some View {
    switch drawing {
    case .glass(.backdrop) where !inMenuPanel:
      shape.fill(Color(tint)).background(BackdropImage(backdrop: backdrop).clipShape(shape))
    default:
      shape.fill(Color(tint))
    }
  }
}

/// The part of the backdrop behind this view.
private struct BackdropImage: View {
  let backdrop: GlassBackdrop?

  var body: some View {
    GeometryReader { proxy in
      if let backdrop {
        let frame = proxy.frame(in: .named(GlassBackdrop.space))
        Image(
          decorative: backdrop.image,
          scale: CGFloat(backdrop.image.width) / max(backdrop.size.width, 1)
        )
        .resizable()
        .frame(width: backdrop.size.width, height: backdrop.size.height)
        .offset(x: -frame.minX, y: -frame.minY)
      }
    }
    .accessibilityHidden(true)
  }
}

/// A surface's 1 point border and, for glass, the 1 point light along its top inside it.
struct GlassEdges<S: InsettableShape>: View {
  let shape: S
  let border: DesignColor
  let light: DesignColor?

  var body: some View {
    // The border is the shape less its inset rather than a stroke: offscreen drawing marks a
    // stroked capsule's ends, and the two look the same on screen.
    ZStack {
      if let light {
        Crescent(
          shape: shape.inset(by: 1), cut: shape.inset(by: 1).offset(y: 1), color: Color(light))
      }
      Crescent(shape: shape, cut: shape.inset(by: 1), color: Color(border))
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

/// A shape less another drawn over it: a border is the shape less its inset, and the light inside
/// its top edge, as an inset shadow `0 1 0` draws it, is the shape less itself moved a point down.
private struct Crescent<S: Shape, Cut: Shape>: View {
  let shape: S
  let cut: Cut
  let color: Color

  var body: some View {
    shape.fill(color).mask {
      ZStack {
        shape
        cut.blendMode(.destinationOut)
      }
      .compositingGroup()
    }
  }
}

/// A shadow drawn only outside its shape, as a CSS box shadow is, so a translucent surface over
/// it does not show it through.
struct OuterShadow<S: Shape>: View {
  let shadow: DesignShadow
  let shape: S

  var body: some View {
    let reach = shadow.blur + abs(shadow.x) + abs(shadow.y) + shadow.spread
    // The fill is masked away; it is opaque so the shadow keeps its colour's own opacity.
    shape.fill(Color(opaque: shadow.color))
      .padding(-shadow.spread)
      .shadow(color: Color(shadow.color), radius: shadow.blur / 2, x: shadow.x, y: shadow.y)
      .mask {
        ZStack {
          Rectangle().padding(-reach)
          shape.blendMode(.destinationOut)
        }
        .compositingGroup()
      }
      .allowsHitTesting(false)
      .accessibilityHidden(true)
  }
}

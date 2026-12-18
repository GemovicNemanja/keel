import CoreText
import KeelDesignConfig
import SwiftUI

/// A paragraph broken greedily, as the design's pages break it: each line takes every word that
/// fits, and a last line may hold one word alone. SwiftUI's own text carries a word down from the
/// line above to keep a last word company, which no modifier turns off, so this view breaks the
/// lines itself and draws each as one line of SwiftUI text. Where the two would break alike it
/// draws as `Text` does. A line feed starts a new paragraph.
public struct GreedyText: View {
  let text: String
  let role: TypeRole
  let weight: TypeWeight
  let lineHeight: Double?
  @Environment(\.keelTokens) private var tokens

  /// Text in a role of the type scale at a weight, in lines `lineHeight` times its size apart
  /// (nil: the face's own line).
  public init(
    _ text: String, role: TypeRole, weight: TypeWeight = .regular, lineHeight: Double? = nil
  ) {
    self.text = text
    self.role = role
    self.weight = weight
    self.lineHeight = lineHeight
  }

  /// The lines, each cut where it ends.
  public var body: some View {
    let face = tokens.face(role, weight: weight)
    let font = Faces.font(face)
    let extra = LineBox.extra(font, multiple: lineHeight)
    let layout = GreedyLines(text: text, face: face, spacing: extra)
    layout {
      // One view for each word a line can start with: the paragraph from that word on, on one
      // line, cut where the line ends.
      ForEach(layout.words.indices, id: \.self) { index in
        Text(verbatim: layout.rest(from: index))
          .fixedSize()
          .frame(
            minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity,
            alignment: .topLeading
          )
          .clipped()
      }
    }
    .font(Font(font))
    .padding(.vertical, extra / 2)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: text))
  }
}

/// `GreedyText`'s layout. Its subviews are one for each word, the paragraph from that word on; it
/// breaks the text at spaces into lines that each take every word that fits the width, as the
/// face measures them, starts a line at each line feed, and shows the subview of each line's first
/// word cut to the line, hiding the rest.
struct GreedyLines: Layout {
  /// The words, in order.
  let words: [String]
  /// The indices of the words that start a paragraph after a line feed.
  let breaks: Set<Int>
  let face: FaceSpec
  /// The space between lines.
  let spacing: Double

  init(text: String, face: FaceSpec, spacing: Double) {
    var words: [String] = []
    var breaks: Set<Int> = []
    for (index, paragraph) in text.components(separatedBy: "\n").enumerated() {
      if index > 0 { breaks.insert(words.count) }
      let parts = paragraph.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
      words.append(contentsOf: parts.isEmpty ? [""] : parts)
    }
    self.words = words
    self.breaks = breaks
    self.face = face
    self.spacing = spacing
  }

  /// The words from `index` to the end of its paragraph, one space apart.
  func rest(from index: Int) -> String {
    let end = breaks.filter { $0 > index }.min() ?? words.count
    return words[index..<end].joined(separator: " ")
  }

  /// The width the face gives `text`.
  func width(_ text: String) -> CGFloat {
    let font = Faces.font(face)
    let attributed = NSAttributedString(
      string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
    let line = CTLineCreateWithAttributedString(attributed)
    return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
  }

  /// The face's own line height.
  var line: CGFloat { CGFloat(LineBox.faceLine(Faces.font(face))) }

  /// The words of each line at `width`, as ranges of `words`; one line per paragraph with no
  /// width.
  func lines(width: CGFloat?) -> [Range<Int>] {
    var lines: [Range<Int>] = []
    var start = 0
    for index in words.indices where index > start {
      let joined = words[start...index].joined(separator: " ")
      if breaks.contains(index) || (width.map { self.width(joined) > $0 + 0.001 } ?? false) {
        lines.append(start..<index)
        start = index
      }
    }
    if !words.isEmpty { lines.append(start..<words.count) }
    return lines
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let lines = lines(width: proposal.width)
    let widest = lines.map { width(words[$0].joined(separator: " ")) }.max() ?? 0
    let count = CGFloat(max(lines.count, 1))
    return CGSize(width: widest, height: count * line + (count - 1) * spacing)
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    // The lines break as they did when the size was asked: the bounds hold the widest line's
    // width rounded to the pixel, which may cut it a fraction short of that line.
    let lines = lines(width: proposal.width)
    let starts = Dictionary(
      uniqueKeysWithValues: lines.enumerated().map { ($1.lowerBound, ($0, $1)) })
    // The next word starts a space past the line's end; the cut falls half a space on.
    let half = width(" ") / 2
    for index in subviews.indices {
      guard let (row, range) = starts[index] else {
        subviews[index].place(at: bounds.origin, anchor: .topLeading, proposal: .zero)
        continue
      }
      subviews[index].place(
        at: CGPoint(x: bounds.minX, y: bounds.minY + CGFloat(row) * (line + spacing)),
        anchor: .topLeading,
        proposal: ProposedViewSize(
          width: width(words[range].joined(separator: " ")) + half, height: line)
      )
    }
  }
}

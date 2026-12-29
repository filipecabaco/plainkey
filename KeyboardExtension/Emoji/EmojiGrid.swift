import CoreText
import UIKit

/// Draws emoji without a label's side effect: iOS keeps the bitmap of every
/// emoji it draws with the system's font, over 150 MB for all of them, and ends
/// keyboards that use much less. A font loaded here takes its bitmaps with it.
@MainActor
final class EmojiPainter {
    static let shared = EmojiPainter()

    private var font: CTFont?
    private var drawn = 0
    private let file: URL? = {
        let sample = "😀" as CFString
        let font = CTFontCreateForString(UIFont.systemFont(ofSize: 34), sample, CFRange(location: 0, length: CFStringGetLength(sample)))
        return CTFontCopyAttribute(font, kCTFontURLAttribute) as? URL
    }()

    func image(of emoji: String, fitting size: CGSize, scale: CGFloat) -> UIImage? {
        guard size.width >= 1, size.height >= 1 else { return nil }
        let pointSize = min(size.height * 0.76, 34)
        if drawn % 60 == 0 { font = nil }
        drawn += 1
        if font.map({ CTFontGetSize($0) != pointSize }) ?? true { font = load(pointSize) }
        // Without the file, the system's font still draws them all.
        let font: Any = font ?? UIFont.systemFont(ofSize: pointSize)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: emoji, attributes: [.font: font]))
        var ascent: CGFloat = 0, descent: CGFloat = 0
        let width = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
        guard width > 0 else { return nil }
        let shrink = min(1, size.width / width)
        let format = UIGraphicsImageRendererFormat()
        format.scale = max(scale, 1)
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let context = renderer.cgContext
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: shrink, y: -shrink)
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: -width / 2, y: (descent - ascent) / 2)
            CTLineDraw(line, context)
        }
    }

    private func load(_ size: CGFloat) -> CTFont? {
        guard let file, let data = CGDataProvider(url: file as CFURL), let font = CGFont(data) else { return nil }
        return CTFontCreateWithGraphicsFont(font, size, nil, nil)
    }
}

/// Emoji in columns that scroll sideways, under a heading per section. With
/// one row and no headings it shows search results.
final class EmojiGrid: UICollectionView, UICollectionViewDataSource, UICollectionViewDelegate {
    struct Section {
        let title: String?
        let emoji: [String]
    }

    var sections: [Section] = [] {
        didSet {
            reloadData()
            contentOffset = .zero
        }
    }
    var onPick: (String) -> Void = { _ in }
    /// The section at the left edge, while scrolling.
    var onScroll: (Int) -> Void = { _ in }

    init(rows: Int, columns: CGFloat) {
        super.init(frame: .zero, collectionViewLayout: EmojiLayout(rows: rows, columns: columns))
        backgroundColor = .clear
        hideEdgeEffects()
        showsHorizontalScrollIndicator = false
        alwaysBounceHorizontal = true
        // Let emoji slide to the edge of the screen, not stop at the padding.
        clipsToBounds = false
        dataSource = self
        delegate = self
        register(Cell.self, forCellWithReuseIdentifier: "emoji")
        register(Heading.self, forSupplementaryViewOfKind: EmojiLayout.heading, withReuseIdentifier: "heading")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show(section: Int) {
        layoutIfNeeded()
        guard let layout = collectionViewLayout as? EmojiLayout, section < layout.starts.count else { return }
        let end = max(contentSize.width - bounds.width, 0)
        setContentOffset(CGPoint(x: min(layout.starts[section], end), y: 0), animated: false)
        onScroll(section)
    }

    func numberOfSections(in _: UICollectionView) -> Int { sections.count }
    func collectionView(_: UICollectionView, numberOfItemsInSection section: Int) -> Int { sections[safe: section]?.emoji.count ?? 0 }

    func collectionView(_: UICollectionView, cellForItemAt path: IndexPath) -> UICollectionViewCell {
        let cell = dequeueReusableCell(withReuseIdentifier: "emoji", for: path) as! Cell
        cell.emoji = emoji(at: path)
        return cell
    }

    func collectionView(_: UICollectionView, viewForSupplementaryElementOfKind kind: String, at path: IndexPath) -> UICollectionReusableView {
        let heading = dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "heading", for: path) as! Heading
        heading.label.text = sections[safe: path.section]?.title
        return heading
    }

    func collectionView(_: UICollectionView, didSelectItemAt path: IndexPath) {
        if let emoji = emoji(at: path) { onPick(emoji) }
    }

    /// nil when a tap lands just as the search results change.
    private func emoji(at path: IndexPath) -> String? { sections[safe: path.section]?.emoji[safe: path.item] }

    func scrollViewDidScroll(_: UIScrollView) {
        guard isDragging || isDecelerating, let layout = collectionViewLayout as? EmojiLayout else { return }
        onScroll(layout.starts.lastIndex { $0 <= contentOffset.x + bounds.width / 3 } ?? 0)
    }

    private final class Cell: UICollectionViewCell {
        var emoji: String? { didSet { if emoji != oldValue { draw() } } }
        private let image = UIImageView()
        private var drawnSize = CGSize.zero

        override init(frame: CGRect) {
            super.init(frame: frame)
            image.contentMode = .center
            contentView.addSubview(image)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        override func layoutSubviews() {
            super.layoutSubviews()
            image.frame = contentView.bounds
            if bounds.size != drawnSize { draw() }
        }

        private func draw() {
            drawnSize = bounds.size
            image.image = emoji.flatMap { EmojiPainter.shared.image(of: $0, fitting: bounds.size, scale: traitCollection.displayScale) }
        }

        override var isHighlighted: Bool { didSet { image.alpha = isHighlighted ? 0.4 : 1 } }

        override var isAccessibilityElement: Bool { get { true } set {} }
        override var accessibilityLabel: String? { get { emoji } set {} }
        override var accessibilityTraits: UIAccessibilityTraits { get { .keyboardKey } set {} }
    }

    private final class Heading: UICollectionReusableView {
        let label = UILabel()

        override init(frame: CGRect) {
            super.init(frame: frame)
            label.font = .systemFont(ofSize: 13, weight: .medium)
            label.textColor = .secondaryLabel
            label.accessibilityTraits = .header
            label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            label.frame = bounds.insetBy(dx: 6, dy: 0)
            addSubview(label)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    }
}

/// Fills each section top to bottom, then left to right. The half column at
/// the edge shows there is more.
private final class EmojiLayout: UICollectionViewLayout {
    static let heading = "heading"
    private let rows: Int
    private let columns: CGFloat
    private(set) var starts: [CGFloat] = []
    private var items: [[UICollectionViewLayoutAttributes]] = []
    private var headings: [UICollectionViewLayoutAttributes] = []
    private var width: CGFloat = 0

    init(rows: Int, columns: CGFloat) {
        self.rows = rows
        self.columns = columns
        super.init()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func prepare() {
        starts = []
        items = []
        headings = []
        width = 0
        guard let grid = collectionView as? EmojiGrid, grid.bounds.height > 0 else { return }
        let top: CGFloat = grid.sections.contains { $0.title != nil } ? 20 : 0
        let size = CGSize(width: grid.bounds.width / columns, height: (grid.bounds.height - top) / CGFloat(rows))
        for (section, content) in grid.sections.enumerated() {
            if section > 0 { width += 16 }
            starts.append(width)
            items.append(content.emoji.indices.map { item in
                let attributes = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: item, section: section))
                attributes.frame = CGRect(x: width + CGFloat(item / rows) * size.width, y: top + CGFloat(item % rows) * size.height, width: size.width, height: size.height)
                return attributes
            })
            // One column of emoji is narrower than its heading.
            let across = CGFloat((content.emoji.count + rows - 1) / rows) * size.width
            let sectionWidth = content.title == nil ? across : max(across, 90)
            if content.title != nil {
                let attributes = UICollectionViewLayoutAttributes(forSupplementaryViewOfKind: Self.heading, with: IndexPath(item: 0, section: section))
                attributes.frame = CGRect(x: width, y: 0, width: sectionWidth, height: top)
                headings.append(attributes)
            }
            width += sectionWidth
        }
    }

    override var collectionViewContentSize: CGSize { CGSize(width: width, height: collectionView?.bounds.height ?? 0) }

    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        // A little more on each side, for the emoji beyond the padding.
        let rect = rect.insetBy(dx: -40, dy: 0)
        return (items.joined() + headings).filter { $0.frame.intersects(rect) }
    }

    override func layoutAttributesForItem(at path: IndexPath) -> UICollectionViewLayoutAttributes? { items[safe: path.section]?[safe: path.item] }
    override func layoutAttributesForSupplementaryView(ofKind _: String, at path: IndexPath) -> UICollectionViewLayoutAttributes? { headings.first { $0.indexPath.section == path.section } }
    override func shouldInvalidateLayout(forBoundsChange new: CGRect) -> Bool { new.size != collectionView?.bounds.size }
}

/// The search text. The keyboard types into this instead of the app's field
/// while the user is searching.
final class SearchQuery: NSObject, UIKeyInput {
    var text = ""
    var hasText: Bool { !text.isEmpty }
    func insertText(_ s: String) { text += s }
    func deleteBackward() { _ = text.popLast() }
}

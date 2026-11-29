import PencilKit
import UIKit

/// Exports an infinite canvas with content-aware page breaks. Cards are
/// packed whole into rows and pages: a card that would cross the bottom of a
/// page moves to the next one instead of being cut in half.
enum CanvasPDFExporter {
    static let margin: CGFloat = 36
    static let gap: CGFloat = 18
    static let titleHeight: CGFloat = 34

    static func export(_ board: CanvasBoard) throws -> URL {
        let pageSize = NoteBackground.templateExportSize
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(exportFileName(board.name, fallback: "Canvas"))
            .appendingPathExtension("pdf")
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: board.name]
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: pageSize), format: format)

        let visible = Set(board.layers.filter(\.isVisible).map(\.id))
        let cards = board.nodes
            .filter { visible.contains($0.layerID) }
            .sorted { left, right in
                let tolerance = max(left.size.height, right.size.height) * 0.45
                if abs(left.position.y - right.position.y) > tolerance {
                    return left.position.y < right.position.y
                }
                return left.position.x < right.position.x
            }

        try renderer.writePDF(to: url) { context in
            context.beginPage(withBounds: CGRect(origin: .zero, size: pageSize), pageInfo: [:])
            var cursor = CGPoint(x: Self.margin, y: Self.margin + Self.titleHeight)
            var rowHeight: CGFloat = 0

            for node in cards {
                let maxWidth = pageSize.width - Self.margin * 2
                let width = max(60, min(node.size.width, maxWidth))
                let height = max(50, min(node.size.height, pageSize.height - Self.margin * 2 - Self.titleHeight))

                if cursor.x + width > pageSize.width - Self.margin {
                    cursor.x = Self.margin
                    cursor.y += rowHeight + Self.gap
                    rowHeight = 0
                }
                if cursor.y + height > pageSize.height - Self.margin {
                    context.beginPage(withBounds: CGRect(origin: .zero, size: pageSize), pageInfo: [:])
                    cursor = CGPoint(x: Self.margin, y: Self.margin)
                    rowHeight = 0
                }

                let rect = CGRect(x: cursor.x, y: cursor.y, width: width, height: height)
                draw(node, in: rect, context: context.cgContext)
                cursor.x += width + Self.gap
                rowHeight = max(rowHeight, height)
            }
        }
        return url
    }

    private static func draw(_ node: CanvasNode, in rect: CGRect, context: CGContext) {
        UIGraphicsPushContext(context)
        defer { UIGraphicsPopContext() }

        let background = UIBezierPath(roundedRect: rect, cornerRadius: 10)
        UIColor.secondarySystemBackground.setFill()
        background.fill()
        UIColor.separator.setStroke()
        background.lineWidth = 0.7
        background.stroke()

        let inset = rect.insetBy(dx: 10, dy: 8)
        switch node.kind {
        case let .text(text):
            drawText(text, in: inset, size: 15, bold: false)
        case let .ink(data):
            if let image = inkImage(data) {
                image.draw(in: inset)
            } else {
                drawText(tr("Handwriting"), in: inset, size: 14, bold: true)
            }
        case let .image(data):
            if let image = UIImage(data: data) {
                image.draw(in: inset)
            }
        case let .note(id):
            drawBadge("doc.text", title: node.title.isEmpty ? tr("Note") : node.title, id: id.uuidString, in: inset)
        case let .pdf(id, page):
            drawBadge("doc.richtext", title: "\(node.title) · \(page + 1)", id: id.uuidString, in: inset)
        case let .link(url):
            let label = node.title.isEmpty ? url : node.title
            drawText(label, in: inset, size: 13, bold: false)
            drawText(url, in: CGRect(x: inset.minX, y: inset.maxY - 16, width: inset.width, height: 16), size: 10, bold: false)
        }
    }

    private static func drawText(_ text: String, in rect: CGRect, size: CGFloat, bold: Bool) {
        let font: UIFont = bold ? .boldSystemFont(ofSize: size) : .systemFont(ofSize: size)
        NSString(string: text).draw(
            in: rect,
            withAttributes: [.font: font, .foregroundColor: UIColor.label]
        )
    }

    private static func drawBadge(_ symbol: String, title: String, id: String, in rect: CGRect) {
        let image = UIImage(systemName: symbol)?
            .withTintColor(.systemIndigo, renderingMode: .alwaysOriginal)
        if let image {
            image.draw(in: CGRect(x: rect.minX, y: rect.minY + 2, width: 20, height: 20))
        }
        drawText(title, in: CGRect(x: rect.minX + 26, y: rect.minY, width: rect.width - 26, height: 22), size: 14, bold: true)
        drawText(id, in: CGRect(x: rect.minX, y: rect.minY + 26, width: rect.width, height: 14), size: 9, bold: false)
    }

    private static func inkImage(_ data: Data) -> UIImage? {
        guard !data.isEmpty, let drawing = try? PKDrawing(data: data), !drawing.strokes.isEmpty else { return nil }
        return InkSnapshot.onWhite(of: drawing, from: drawing.bounds, scale: 1)
    }
}

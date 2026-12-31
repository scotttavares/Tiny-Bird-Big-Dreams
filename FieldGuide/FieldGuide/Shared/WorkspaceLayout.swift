import CoreGraphics
import Foundation

/// Where each part of the workspace goes for a posture. Pure geometry, unit-tested.
///
/// Every posture uses the same set of panes. Only their frames change, so SwiftUI keeps each
/// view's identity (the canvas above all) and animates the frames between postures.
struct WorkspaceFrames: Equatable, Sendable {
    var header: CGRect
    var reference: CGRect
    var gutter: CGRect
    var canvas: CGRect
    var tools: CGRect
    /// The page's title, on the same sheet as the drawing or the reference.
    var title: CGRect = .zero
    /// The sheet of paper being drawn on, with its caption if that sits underneath.
    var page: CGRect = .zero
    /// The sheet the reference sits on.
    var leftSheet: CGRect = .zero

    var showsReference: Bool
    var showsGutter: Bool
    var showsTools: Bool
    /// When there's no room for a title of its own, it goes in the header.
    var showsTitle = false
}

enum WorkspaceLayout {
    static let margin: CGFloat = 12

    static func frames(
        posture: Posture,
        size: CGSize,
        hinge: CGRect,
        headerHeight: CGFloat,
        toolHeight: CGFloat,
        title placement: TitlePlacement = .above,
        titleHeight: CGFloat = 0
    ) -> WorkspaceFrames {
        let m = margin
        let width = max(size.width, 0)
        let height = max(size.height, 0)

        switch posture {
        case .book:
            // An open book: a sheet either side of the hinge, and a bar under each. Nothing crosses the hinge.
            let leftWidth = max(hinge.minX, 0)
            let rightX = min(hinge.maxX, width)
            let rightWidth = max(width - rightX, 0)
            let barY = max(height - toolHeight - m, 0)
            let tools = CGRect(x: rightX + m, y: barY, width: max(rightWidth - 2 * m, 0), height: toolHeight)
            let header = CGRect(x: m, y: barY + (toolHeight - headerHeight) / 2, width: max(leftWidth - 2 * m, 0), height: headerHeight)

            let room = max(barY - 2 * m, 0)
            let showsTitle = titleHeight > 0 && room > titleHeight * 4
            let caption = showsTitle && placement == .below ? titleHeight : 0
            let fitted = fittedPage(in: CGSize(width: max(rightWidth - m, 0), height: room - caption))
            let sheetHeight = fitted.height + caption
            let top = m + (room - sheetHeight) / 2
            let canvas = CGRect(x: rightX, y: top, width: fitted.width, height: fitted.height)
            let page = CGRect(x: rightX, y: top, width: fitted.width, height: sheetHeight)

            // The left sheet mirrors the page, unless that's too narrow to use.
            let leftRoom = max(leftWidth - m, 0)
            let sheetWidth = min(leftRoom, max(fitted.width, 320))
            let leftSheet = CGRect(x: leftWidth - sheetWidth, y: top, width: sheetWidth, height: sheetHeight)
            var reference = inset(leftSheet, by: 14)
            var title = CGRect.zero
            if showsTitle {
                if placement == .above {
                    title = CGRect(x: leftSheet.minX + 20, y: top + 10, width: max(sheetWidth - 40, 0), height: titleHeight)
                    reference.size.height = max(reference.maxY - title.maxY - 6, 0)
                    reference.origin.y = title.maxY + 6
                } else {
                    title = CGRect(x: canvas.minX, y: canvas.maxY, width: canvas.width, height: titleHeight)
                }
            }
            return WorkspaceFrames(header: header, reference: reference, gutter: hinge, canvas: canvas, tools: tools,
                                   title: title, page: page, leftSheet: leftSheet,
                                   showsReference: true, showsGutter: true, showsTools: true, showsTitle: showsTitle)

        case .laptop:
            // Top half: header + reference. Bottom half: canvas + tools. Too shallow for a title of its own.
            let topHeight = max(hinge.minY, 0)
            let bottomY = min(hinge.maxY, height)
            let header = CGRect(x: m, y: m, width: max(width - 2 * m, 0), height: headerHeight)
            let leftSheet = CGRect(x: m, y: header.maxY + m / 2, width: header.width, height: max(topHeight - header.maxY - 1.5 * m, 0))
            let tools = CGRect(x: m, y: max(height - toolHeight - m, bottomY), width: header.width, height: toolHeight)
            let canvas = CGRect(x: m, y: bottomY + m, width: header.width, height: max(tools.minY - bottomY - 2 * m, 0))
            return WorkspaceFrames(header: header, reference: inset(leftSheet, by: 10), gutter: hinge, canvas: canvas, tools: tools,
                                   page: pageRect(in: canvas), leftSheet: leftSheet,
                                   showsReference: true, showsGutter: true, showsTools: true)

        case .closed:
            // Single page: header, title and drawing as one sheet, tools.
            let header = CGRect(x: m, y: m, width: max(width - 2 * m, 0), height: headerHeight)
            let tools = CGRect(x: m, y: max(height - toolHeight - m, 0), width: header.width, height: toolHeight)
            let side: CGFloat = UserDefaults.standard.integer(forKey: "FGProbe") == 6 ? 24 : 8
            let room = CGRect(x: side, y: header.maxY + m / 2, width: max(width - 2 * side, 0), height: max(tools.minY - header.maxY - m, 0))
            let reference = CGRect(x: header.minX, y: header.minY, width: 0, height: header.height)
            let gutter = CGRect(x: width / 2, y: 0, width: 0, height: height)

            let drawing = fittedPage(in: room.size)
            // The title only takes space the page can't use.
            let showsTitle = titleHeight > 0 && drawing.width >= room.width - 0.5 && drawing.height + titleHeight <= room.height
            guard showsTitle else {
                return WorkspaceFrames(header: header, reference: reference, gutter: gutter, canvas: room, tools: tools,
                                       page: pageRect(in: room), showsReference: false, showsGutter: false, showsTools: true)
            }
            let page = CGRect(x: room.minX, y: room.minY + (room.height - drawing.height - titleHeight) / 2,
                              width: room.width, height: drawing.height + titleHeight)
            let isAbove = placement == .above
            let title = CGRect(x: page.minX, y: isAbove ? page.minY : page.maxY - titleHeight, width: page.width, height: titleHeight)
            var canvas = CGRect(x: page.minX, y: isAbove ? title.maxY : page.minY, width: page.width, height: drawing.height)
            switch UserDefaults.standard.integer(forKey: "FGProbe") {
            case 3: canvas = canvas.insetBy(dx: 0, dy: -40)
            case 7: canvas = canvas.insetBy(dx: -4, dy: -4)
            case 8: canvas = CGRect(x: canvas.minX, y: canvas.minY.rounded(), width: canvas.width, height: canvas.height.rounded(.up))
            default: break
            }
            return WorkspaceFrames(header: header, reference: reference, gutter: gutter, canvas: canvas, tools: tools,
                                   title: title, page: page,
                                   showsReference: false, showsGutter: false, showsTools: true, showsTitle: true)

        case .tent:
            // The page, large and read-only. Tools slide off the bottom edge.
            let header = CGRect(x: m, y: m, width: max(width - 2 * m, 0), height: headerHeight)
            let canvas = CGRect(x: 2 * m, y: header.maxY + m, width: max(width - 4 * m, 0), height: max(height - header.maxY - 3 * m, 0))
            let tools = CGRect(x: m, y: height + m, width: header.width, height: toolHeight)
            let reference = CGRect(x: header.minX, y: header.minY, width: 0, height: header.height)
            return WorkspaceFrames(header: header, reference: reference, gutter: CGRect(x: width / 2, y: 0, width: 0, height: height),
                                   canvas: canvas, tools: tools, page: pageRect(in: canvas),
                                   showsReference: false, showsGutter: false, showsTools: false)
        }
    }

    /// Where a whole page lands, fitted and centred, inside a pane.
    static func pageRect(in pane: CGRect) -> CGRect {
        let fitted = fittedPage(in: pane.size)
        return CGRect(x: pane.midX - fitted.width / 2, y: pane.midY - fitted.height / 2, width: fitted.width, height: fitted.height)
    }

    static func fittedPage(in size: CGSize) -> CGSize {
        let page = PageGeometry.size
        let scale = max(min(size.width / page.width, size.height / page.height), 0)
        return CGSize(width: page.width * scale, height: page.height * scale)
    }

    private static func inset(_ rect: CGRect, by amount: CGFloat) -> CGRect {
        CGRect(x: rect.minX + amount, y: rect.minY + amount, width: max(rect.width - 2 * amount, 0), height: max(rect.height - 2 * amount, 0))
    }
}

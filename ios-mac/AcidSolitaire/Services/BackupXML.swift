import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// Exports/imports settings, statistics, unfinished game lists and in-progress games as one XML file.
///
/// <AcidSolitaireBackup version="1" created="...">
///   <Settings><Setting key="volume" value="0.8"/>…</Settings>
///   <Stats><Game kind="solitaire" played="12" won="9" …/>…</Stats>
///   <Unfinished><Game kind="solitaire" numbers="123,456"/>…</Unfinished>
///   <SavedGames><Game kind="solitaire">base64 JSON</Game>…</SavedGames>
/// </AcidSolitaireBackup>
enum BackupXML {
    static let rootName = "AcidSolitaireBackup"

    enum RestoreError: LocalizedError {
        case notXML, wrongFile
        var errorDescription: String? {
            switch self {
            case .notXML: return "The file couldn't be read as XML."
            case .wrongFile: return "This isn't an AcidSolitaire backup file."
            }
        }
    }

    // MARK: - Export

    @MainActor
    static func makeBackup() -> Data {
        let settings = AppSettings.shared
        let stats = StatsStore.shared
        var x = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        x += "<\(rootName) version=\"1\" created=\"\(escape(ISO8601DateFormatter().string(from: Date())))\">\n"

        x += "  <Settings>\n"
        for (k, v) in settings.exportValues().sorted(by: { $0.key < $1.key }) {
            x += "    <Setting key=\"\(escape(k))\" value=\"\(escape(v))\"/>\n"
        }
        x += "  </Settings>\n"

        x += "  <Stats>\n"
        for kind in GameKind.allCases {
            let s = stats.stats(for: kind)
            var attrs = "kind=\"\(kind.rawValue)\""
            for f in GameStats.fields { attrs += " \(f.key)=\"\(s[keyPath: f.path])\"" }
            x += "    <Game \(attrs)/>\n"
        }
        x += "  </Stats>\n"

        x += "  <Unfinished>\n"
        for kind in GameKind.allCases {
            let list = stats.unfinished(for: kind).map(String.init).joined(separator: ",")
            x += "    <Game kind=\"\(kind.rawValue)\" numbers=\"\(list)\"/>\n"
        }
        x += "  </Unfinished>\n"

        x += "  <SavedGames>\n"
        for kind in GameKind.allCases {
            if let data = UserDefaults.standard.data(forKey: GameController.storageKey(kind)) {
                x += "    <Game kind=\"\(kind.rawValue)\">\(data.base64EncodedString())</Game>\n"
            }
        }
        x += "  </SavedGames>\n"
        x += "</\(rootName)>\n"
        return Data(x.utf8)
    }

    static var suggestedFileName: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return "AcidSolitaire Backup \(f.string(from: Date()))"
    }

    // MARK: - Import

    @MainActor
    static func restore(from data: Data, controller: GameController) throws {
        let parser = TreeParser(data: data)
        guard let root = parser.parse() else { throw RestoreError.notXML }
        guard root.name == rootName else { throw RestoreError.wrongFile }

        if let settingsNode = root.child("Settings") {
            var values: [String: String] = [:]
            for s in settingsNode.children where s.name == "Setting" {
                if let k = s.attributes["key"], let v = s.attributes["value"] { values[k] = v }
            }
            AppSettings.shared.importValues(values)
        }

        var newStats: [String: GameStats] = [:]
        for g in root.child("Stats")?.children ?? [] where g.name == "Game" {
            guard let kind = g.attributes["kind"], GameKind(rawValue: kind) != nil else { continue }
            var s = GameStats()
            for f in GameStats.fields {
                if let v = g.attributes[f.key].flatMap(Int.init) { s[keyPath: f.path] = v }
            }
            newStats[kind] = s
        }

        var newUnfinished: [String: [Int]] = [:]
        for g in root.child("Unfinished")?.children ?? [] where g.name == "Game" {
            guard let kind = g.attributes["kind"], GameKind(rawValue: kind) != nil else { continue }
            newUnfinished[kind] = (g.attributes["numbers"] ?? "").split(separator: ",").compactMap { Int($0) }
        }
        StatsStore.shared.replaceAll(stats: newStats, unfinished: newUnfinished)

        for g in root.child("SavedGames")?.children ?? [] where g.name == "Game" {
            guard let raw = g.attributes["kind"], let kind = GameKind(rawValue: raw),
                  let data = Data(base64Encoded: g.text.trimmingCharacters(in: .whitespacesAndNewlines)),
                  (try? JSONDecoder().decode(Board.self, from: data)) != nil else { continue }
            UserDefaults.standard.set(data, forKey: GameController.storageKey(kind))
        }

        controller.reloadAfterRestore()
        Task { await WallpaperManager.shared.shuffle() }
    }

    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}

// MARK: - Minimal XML tree parser

final class BackupNode {
    let name: String
    let attributes: [String: String]
    var children: [BackupNode] = []
    var text = ""

    init(name: String, attributes: [String: String]) {
        self.name = name
        self.attributes = attributes
    }

    func child(_ name: String) -> BackupNode? { children.first { $0.name == name } }
}

final class TreeParser: NSObject, XMLParserDelegate {
    private let parser: XMLParser
    private var stack: [BackupNode] = []
    private var root: BackupNode?

    init(data: Data) {
        parser = XMLParser(data: data)
        super.init()
        parser.delegate = self
    }

    func parse() -> BackupNode? {
        parser.parse() ? root : nil
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let node = BackupNode(name: elementName, attributes: attributeDict)
        stack.last?.children.append(node)
        if root == nil { root = node }
        stack.append(node)
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        _ = stack.popLast()
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        stack.last?.text += string
    }
}

// MARK: - File document for the share/export sheet

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.xml] }

    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

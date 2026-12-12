import Foundation
import SwiftData
import SwiftUI

extension AutoExportSchedule {
    var title: LocalizedStringKey {
        switch self {
        case .weekly: "AutoExport.Schedule.Weekly"
        case .monthly: "AutoExport.Schedule.Monthly"
        }
    }
}

struct AutoExportResult: Equatable {
    let folderName: String
    let entryCount: Int
    let date: Date
}

enum AutoExportError: Error, LocalizedError {
    case noFolderSelected
    case folderUnavailable
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .noFolderSelected:
            String(localized: "AutoExport.Error.NoFolder", defaultValue: "No export folder selected.")
        case .folderUnavailable:
            String(localized: "AutoExport.Error.FolderUnavailable", defaultValue: "The selected export folder is no longer accessible. Please choose it again.")
        case .writeFailed(let message):
            String(localized: "AutoExport.Error.WriteFailed", defaultValue: "Failed to write CSV files: \(message)")
        }
    }
}

@MainActor
enum AutoExportService {
    private static let enabledKey = "autoExportEnabled"
    private static let scheduleKey = "autoExportSchedule"
    private static let bookmarkKey = "autoExportFolderBookmark"
    private static let folderNameKey = "autoExportFolderName"
    private static let lastDateKey = "autoExportLastDate"
    private static let lastErrorKey = "autoExportLastError"

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    static var schedule: AutoExportSchedule {
        get {
            UserDefaults.standard.string(forKey: scheduleKey)
                .flatMap(AutoExportSchedule.init(rawValue:)) ?? .weekly
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: scheduleKey) }
    }

    static var folderName: String? {
        UserDefaults.standard.string(forKey: folderNameKey)
    }

    static var hasFolder: Bool {
        UserDefaults.standard.data(forKey: bookmarkKey) != nil
    }

    static var lastExportDate: Date? {
        get {
            guard let timestamp = UserDefaults.standard.object(forKey: lastDateKey) as? TimeInterval else {
                return nil
            }
            return Date(timeIntervalSince1970: timestamp)
        }
        set {
            if let newValue {
                UserDefaults.standard.set(newValue.timeIntervalSince1970, forKey: lastDateKey)
            } else {
                UserDefaults.standard.removeObject(forKey: lastDateKey)
            }
        }
    }

    static var lastError: String? {
        get { UserDefaults.standard.string(forKey: lastErrorKey) }
        set {
            if let newValue {
                UserDefaults.standard.set(newValue, forKey: lastErrorKey)
            } else {
                UserDefaults.standard.removeObject(forKey: lastErrorKey)
            }
        }
    }

    static func saveFolderBookmark(for url: URL) throws {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }
        let data = try url.bookmarkData(
            options: .minimalBookmark,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        UserDefaults.standard.set(data, forKey: bookmarkKey)
        UserDefaults.standard.set(url.lastPathComponent, forKey: folderNameKey)
        lastError = nil
    }

    static func clearFolderBookmark() {
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
        UserDefaults.standard.removeObject(forKey: folderNameKey)
        UserDefaults.standard.removeObject(forKey: lastErrorKey)
    }

    nonisolated static func isExportDue(
        enabled: Bool,
        schedule: AutoExportSchedule,
        lastExportDate: Date?,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> Bool {
        schedule.isDue(enabled: enabled, lastExportDate: lastExportDate, now: now, calendar: calendar)
    }

    @discardableResult
    static func exportNow(context: ModelContext) throws -> AutoExportResult {
        do {
            guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else {
                throw AutoExportError.noFolderSelected
            }
            var isStale = false
            let folderURL: URL
            do {
                folderURL = try URL(
                    resolvingBookmarkData: data,
                    options: [],
                    relativeTo: nil,
                    bookmarkDataIsStale: &isStale
                )
            } catch {
                throw AutoExportError.folderUnavailable
            }

            let accessed = folderURL.startAccessingSecurityScopedResource()
            defer {
                if accessed { folderURL.stopAccessingSecurityScopedResource() }
            }

            if !accessed && !FileManager.default.isWritableFile(atPath: folderURL.path) {
                throw AutoExportError.folderUnavailable
            }

            if isStale,
               let refreshed = try? folderURL.bookmarkData(
                   options: .minimalBookmark,
                   includingResourceValuesForKeys: nil,
                   relativeTo: nil
               ) {
                UserDefaults.standard.set(refreshed, forKey: bookmarkKey)
            }

            let entries = try context.fetch(FetchDescriptor<SpendEntry>())
            let categories = try context.fetch(FetchDescriptor<TemplateCategory>())
            let templates = try context.fetch(FetchDescriptor<BudgetTemplate>())

            let spendingCSV = CSVExporter.entriesCSVString(entries, categories: categories)
            let budgetsCSV = CSVExporter.monthlyBudgetsCSVString(templates: templates)

            let now = Date.now
            let stamp = now.formatted(.iso8601.year().month().day())
            let spendingURL = folderURL.appendingPathComponent("Funds-Spending-\(stamp).csv")
            let budgetsURL = folderURL.appendingPathComponent("Funds-Budgets-\(stamp).csv")

            try writeCoordinated(spendingCSV, to: spendingURL)
            try writeCoordinated(budgetsCSV, to: budgetsURL)

            if let templateURL = Bundle.main.url(forResource: "Template", withExtension: "numbers") {
                let templateData = try Data(contentsOf: templateURL)
                let numbersData = try NumbersExporter.workbookData(
                    entries: entries,
                    categories: categories,
                    templates: templates,
                    templateData: templateData
                )
                let numbersURL = folderURL.appendingPathComponent("Funds-Backup-\(stamp).numbers")
                try writeCoordinated(numbersData, to: numbersURL)
            }

            lastExportDate = now
            lastError = nil
            return AutoExportResult(
                folderName: folderURL.lastPathComponent,
                entryCount: entries.count,
                date: now
            )
        } catch {
            lastError = error.localizedDescription
            throw error
        }
    }

    static func runIfDue(context: ModelContext) {
        guard hasFolder,
              isExportDue(enabled: isEnabled, schedule: schedule, lastExportDate: lastExportDate) else {
            return
        }
        _ = try? exportNow(context: context)
    }

    private static func writeCoordinated(_ contents: String, to url: URL) throws {
        guard let data = contents.data(using: .utf8) else {
            throw AutoExportError.writeFailed("UTF-8 encoding failed")
        }
        try writeCoordinated(data, to: url)
    }

    private static func writeCoordinated(_ data: Data, to url: URL) throws {
        var coordinationError: NSError?
        var writeError: Error?
        let coordinator = NSFileCoordinator()
        coordinator.coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError) { targetURL in
            do {
                try data.write(to: targetURL, options: .atomic)
            } catch {
                writeError = error
            }
        }
        if let coordinationError {
            throw AutoExportError.writeFailed(coordinationError.localizedDescription)
        }
        if let writeError {
            throw AutoExportError.writeFailed(writeError.localizedDescription)
        }
    }
}

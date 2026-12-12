import Compression
import Foundation

enum NumbersCellValue: Equatable {
    case empty
    case string(String)
    case number(Decimal)
    case date(Date)
    case bool(Bool)
}

struct NumbersTableData: Equatable {
    let sheetName: String
    let tableName: String
    let rows: [[NumbersCellValue]]
}

struct NumbersDocumentData: Equatable {
    let tables: [NumbersTableData]
}

enum NumbersArchiveError: Error, LocalizedError {
    case invalidArchive
    case corruptedIWA
    case missingTemplate
    case unsupportedTemplate

    var errorDescription: String? {
        switch self {
        case .invalidArchive:
            "The file is not a valid Apple Numbers archive."
        case .corruptedIWA:
            "The Apple Numbers archive contains corrupted data."
        case .missingTemplate:
            "The built-in Numbers template could not be found."
        case .unsupportedTemplate:
            "The Numbers template structure is not supported."
        }
    }
}

enum NumbersArchive {

    // MARK: - Public API

    static func read(from url: URL) throws -> NumbersDocumentData {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
            throw NumbersArchiveError.invalidArchive
        }

        if isDirectory.boolValue {
            var iwaFiles: [String: Data] = [:]
            let indexZipURL = url.appendingPathComponent("Index.zip")
            if FileManager.default.fileExists(atPath: indexZipURL.path) {
                let zipData = try Data(contentsOf: indexZipURL)
                let entries = try ZIPArchive.read(data: zipData)
                for entry in entries where entry.name.lowercased().hasSuffix(".iwa") {
                    let normalized = entry.name.hasPrefix("Index/") ? entry.name : "Index/\(entry.name)"
                    iwaFiles[normalized] = entry.data
                }
            }
            let indexDirURL = url.appendingPathComponent("Index").resolvingSymlinksInPath()
            if FileManager.default.fileExists(atPath: indexDirURL.path),
               let enumerator = FileManager.default.enumerator(
                   at: indexDirURL,
                   includingPropertiesForKeys: [.isRegularFileKey]
               ) {
                let prefix = indexDirURL.path.hasSuffix("/") ? indexDirURL.path : indexDirURL.path + "/"
                for case let fileURL as URL in enumerator {
                    guard fileURL.pathExtension.lowercased() == "iwa",
                          (try? fileURL.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
                    let resolvedPath = fileURL.resolvingSymlinksInPath().path
                    let relative = resolvedPath.hasPrefix(prefix)
                        ? String(resolvedPath.dropFirst(prefix.count))
                        : fileURL.lastPathComponent
                    let key = "Index/\(relative)"
                    iwaFiles[key] = try Data(contentsOf: fileURL)
                }
            }
            guard !iwaFiles.isEmpty else {
                throw NumbersArchiveError.invalidArchive
            }
            return try decodeDocument(fromIWAFiles: iwaFiles)
        }

        let data = try Data(contentsOf: url)
        return try read(data: data)
    }

    static func read(data: Data) throws -> NumbersDocumentData {
        let entries = try ZIPArchive.read(data: data)
        var iwaFiles: [String: Data] = [:]
        for entry in entries where entry.name.lowercased().hasPrefix("index/") && entry.name.lowercased().hasSuffix(".iwa") {
            iwaFiles[entry.name] = entry.data
        }
        if iwaFiles.isEmpty {
            if let indexZip = entries.first(where: { $0.name.lowercased() == "index.zip" }) {
                let inner = try ZIPArchive.read(data: indexZip.data)
                for entry in inner where entry.name.lowercased().hasSuffix(".iwa") {
                    let normalized = entry.name.hasPrefix("Index/") ? entry.name : "Index/\(entry.name)"
                    iwaFiles[normalized] = entry.data
                }
            }
        }
        guard !iwaFiles.isEmpty else {
            throw NumbersArchiveError.invalidArchive
        }
        return try decodeDocument(fromIWAFiles: iwaFiles)
    }

    static func write(tables: [String: [[NumbersCellValue]]], templateData: Data) throws -> Data {
        var zipEntries = try ZIPArchive.read(data: templateData)
        var entryIndexByName: [String: Int] = [:]
        for (idx, entry) in zipEntries.enumerated() {
            entryIndexByName[entry.name] = idx
        }

        var fileSegments: [String: [IWASegment]] = [:]
        var objectToFile: [UInt64: String] = [:]
        var objects: [UInt64: (type: UInt32, payload: Data)] = [:]

        for entry in zipEntries where entry.name.hasPrefix("Index/") && entry.name.hasSuffix(".iwa") {
            let unpacked = try IWAFraming.unpack(entry.data)
            let segments = try IWASegment.parseAll(from: unpacked)
            fileSegments[entry.name] = segments
            for seg in segments {
                objectToFile[seg.identifier] = entry.name
                if let first = seg.messages.first {
                    objects[seg.identifier] = (first.type, first.payload)
                }
            }
        }

        guard let docObj = objects[1],
              let metaFile = objectToFile[2],
              let metaObj = objects[2] else {
            throw NumbersArchiveError.unsupportedTemplate
        }

        let docProto = try ProtoMessage(data: docObj.payload)
        var metaProto = try ProtoMessage(data: metaObj.payload)
        var nextObjectID = metaProto.firstVarint(1) ?? 1_000_000

        var modifiedFiles: Set<String> = []
        var newTileFiles: [(name: String, data: Data)] = []
        var newTileRefsForCalcEngine: [UInt64] = []
        var newTileComponents: [ProtoMessage] = []

        let sheetRefs = docProto.allMessages(1).compactMap { $0.firstVarint(1) }

        for sheetID in sheetRefs {
            guard let sheetObj = objects[sheetID], sheetObj.type == 2 else { continue }
            let sheetProto = try ProtoMessage(data: sheetObj.payload)
            guard let sheetName = sheetProto.firstString(1),
                  let newRows = tables[sheetName] else {
                continue
            }

            let drawableRefs = sheetProto.allMessages(2).compactMap { $0.firstVarint(1) }
            var targetTableModelID: UInt64?
            for dID in drawableRefs {
                guard let dObj = objects[dID], dObj.type == 6000 else { continue }
                let tiProto = try ProtoMessage(data: dObj.payload)
                if let tmID = tiProto.firstMessage(2)?.firstVarint(1) {
                    targetTableModelID = tmID
                    break
                }
            }
            guard let tableModelID = targetTableModelID,
                  let tmObj = objects[tableModelID],
                  tmObj.type == 6001,
                  let tmFile = objectToFile[tableModelID] else {
                throw NumbersArchiveError.unsupportedTemplate
            }

            var tmProto = try ProtoMessage(data: tmObj.payload)
            guard var dataStore = tmProto.firstMessage(4),
                  let stringTableID = dataStore.firstMessage(4)?.firstVarint(1),
                  let stringTableFile = objectToFile[stringTableID],
                  let stringTableObj = objects[stringTableID],
                  let rowHeadersBucketID = dataStore.firstMessage(1)?.firstMessage(2)?.firstVarint(1),
                  let rowHeadersFile = objectToFile[rowHeadersBucketID],
                  let rowHeadersObj = objects[rowHeadersBucketID],
                  let colHeadersBucketID = dataStore.firstMessage(2)?.firstVarint(1),
                  let colHeadersFile = objectToFile[colHeadersBucketID],
                  let colHeadersObj = objects[colHeadersBucketID],
                  var tilesMsg = dataStore.firstMessage(3),
                  let firstTileID = tilesMsg.firstMessage(1)?.firstMessage(2)?.firstVarint(1),
                  let firstTileFile = objectToFile[firstTileID] else {
                throw NumbersArchiveError.unsupportedTemplate
            }

            let rowCount = max(1, newRows.count)
            let colCount = max(1, newRows.map(\.count).max() ?? 1)

            var stringKeys: [String: Int32] = [:]
            var orderedStrings: [(key: UInt64, refCount: UInt64, text: String)] = []
            for row in newRows {
                for cell in row {
                    if case .string(let s) = cell {
                        if let existingKey = stringKeys[s] {
                            let idx = Int(existingKey - 1)
                            orderedStrings[idx].refCount += 1
                        } else {
                            let key = UInt64(orderedStrings.count + 1)
                            stringKeys[s] = Int32(key)
                            orderedStrings.append((key: key, refCount: 1, text: s))
                        }
                    }
                }
            }

            var stringTableProto = try ProtoMessage(data: stringTableObj.payload)
            if stringTableProto.firstVarint(1) == nil {
                stringTableProto.setVarint(1, value: 1)
            }
            stringTableProto.setVarint(2, value: UInt64(orderedStrings.count + 1))
            stringTableProto.remove(3)
            for item in orderedStrings {
                var entry = ProtoMessage()
                entry.setVarint(1, value: item.key)
                entry.setVarint(2, value: item.refCount)
                entry.setString(3, value: item.text)
                stringTableProto.appendData(3, data: entry.encode())
            }
            try replaceSegmentPayload(
                in: &fileSegments,
                file: stringTableFile,
                objectID: stringTableID,
                newPayload: stringTableProto.encode(),
                newObjectReferences: nil
            )
            modifiedFiles.insert(stringTableFile)

            var rowCellCounts = [Int](repeating: 0, count: rowCount)
            var colCellCounts = [Int](repeating: 0, count: colCount)
            for (r, row) in newRows.enumerated() {
                for (c, cell) in row.enumerated() where cell != .empty {
                    rowCellCounts[r] += 1
                    colCellCounts[c] += 1
                }
            }

            var rowHeaderProto = try ProtoMessage(data: rowHeadersObj.payload)
            if rowHeaderProto.firstVarint(1) == nil {
                rowHeaderProto.setVarint(1, value: 1)
            }
            rowHeaderProto.remove(2)
            for r in 0..<rowCount {
                var h = ProtoMessage()
                h.setVarint(1, value: UInt64(r))
                h.setFloat(2, value: 22.0)
                h.setVarint(3, value: 0)
                h.setVarint(4, value: UInt64(rowCellCounts[r]))
                rowHeaderProto.appendData(2, data: h.encode())
            }
            try replaceSegmentPayload(
                in: &fileSegments,
                file: rowHeadersFile,
                objectID: rowHeadersBucketID,
                newPayload: rowHeaderProto.encode(),
                newObjectReferences: nil
            )
            modifiedFiles.insert(rowHeadersFile)

            var colHeaderProto = try ProtoMessage(data: colHeadersObj.payload)
            if colHeaderProto.firstVarint(1) == nil {
                colHeaderProto.setVarint(1, value: 1)
            }
            colHeaderProto.remove(2)
            for c in 0..<colCount {
                var h = ProtoMessage()
                h.setVarint(1, value: UInt64(c))
                h.setFloat(2, value: 98.0)
                h.setVarint(3, value: 0)
                h.setVarint(4, value: UInt64(colCellCounts[c]))
                colHeaderProto.appendData(2, data: h.encode())
            }
            try replaceSegmentPayload(
                in: &fileSegments,
                file: colHeadersFile,
                objectID: colHeadersBucketID,
                newPayload: colHeaderProto.encode(),
                newObjectReferences: nil
            )
            modifiedFiles.insert(colHeadersFile)

            let tileSize = 256
            let chunkCount = max(1, (rowCount + tileSize - 1) / tileSize)
            var allocatedTileIDs: [UInt64] = []
            var addedTileIDs: [UInt64] = []

            for tileIndex in 0..<chunkCount {
                let startRow = tileIndex * tileSize
                let endRow = min(rowCount, startRow + tileSize)
                var chunkRows: [[NumbersCellValue]] = []
                for r in startRow..<endRow {
                    if r < newRows.count {
                        chunkRows.append(newRows[r])
                    } else {
                        chunkRows.append([])
                    }
                }

                let tilePayload = try encodeTile(
                    rows: chunkRows,
                    colCount: colCount,
                    stringKeys: stringKeys
                )

                if tileIndex == 0 {
                    allocatedTileIDs.append(firstTileID)
                    try replaceSegmentPayload(
                        in: &fileSegments,
                        file: firstTileFile,
                        objectID: firstTileID,
                        newPayload: tilePayload,
                        newObjectReferences: nil
                    )
                    modifiedFiles.insert(firstTileFile)
                } else {
                    nextObjectID += 1
                    let newTileID = nextObjectID
                    allocatedTileIDs.append(newTileID)
                    addedTileIDs.append(newTileID)
                    newTileRefsForCalcEngine.append(newTileID)

                    var msgInfo = ProtoMessage()
                    msgInfo.setVarint(1, value: 6002)
                    msgInfo.setPackedVarints(2, values: [2, 0, 0])
                    msgInfo.setVarint(3, value: UInt64(tilePayload.count))

                    var archInfo = ProtoMessage()
                    archInfo.setVarint(1, value: newTileID)
                    archInfo.appendData(2, data: msgInfo.encode())

                    let segment = IWASegment(
                        identifier: newTileID,
                        archiveInfo: archInfo,
                        messages: [(info: msgInfo, type: 6002, payload: tilePayload)]
                    )
                    let packed = IWAFraming.pack(segment.encode())
                    newTileFiles.append((name: "Index/Tables/Tile-\(newTileID).iwa", data: packed))

                    var compInfo = ProtoMessage()
                    compInfo.setVarint(1, value: newTileID)
                    compInfo.setString(2, value: "Tables/Tile")
                    compInfo.setString(3, value: "Tables/Tile-\(newTileID)")
                    compInfo.setData(4, data: Data([2, 0, 0]))
                    compInfo.setData(5, data: Data([2, 0, 0]))
                    compInfo.setVarint(8, value: 1)
                    newTileComponents.append(compInfo)
                }
            }

            tilesMsg.remove(1)
            for (tileIdx, tid) in allocatedTileIDs.enumerated() {
                var tileEntry = ProtoMessage()
                tileEntry.setVarint(1, value: UInt64(tileIdx))
                var ref = ProtoMessage()
                ref.setVarint(1, value: tid)
                tileEntry.setData(2, data: ref.encode())
                tilesMsg.appendData(1, data: tileEntry.encode())
            }
            tilesMsg.setVarint(2, value: UInt64(tileSize))
            tilesMsg.setVarint(3, value: 1)

            dataStore.setData(3, data: tilesMsg.encode())
            tmProto.setData(4, data: dataStore.encode())
            tmProto.setVarint(6, value: UInt64(rowCount))
            tmProto.setVarint(7, value: UInt64(colCount))
            tmProto.remove(46)

            var updatedRefs: [UInt64]?
            if !addedTileIDs.isEmpty,
               let tmSegment = fileSegments[tmFile]?.first(where: { $0.identifier == tableModelID }),
               let tmMsg = tmSegment.messages.first {
                var refs = tmMsg.info.packedVarints(5)
                let existingSet = Set(refs)
                for tid in addedTileIDs where !existingSet.contains(tid) {
                    refs.append(tid)
                }
                updatedRefs = refs
            }

            try replaceSegmentPayload(
                in: &fileSegments,
                file: tmFile,
                objectID: tableModelID,
                newPayload: tmProto.encode(),
                newObjectReferences: updatedRefs
            )
            modifiedFiles.insert(tmFile)
        }

        if !newTileComponents.isEmpty {
            metaProto.setVarint(1, value: nextObjectID)

            var updatedFields: [ProtoField] = []
            for field in metaProto.fields {
                if field.number == 3, case .bytes(let compData) = field.value {
                    var comp = try ProtoMessage(data: compData)
                    let pref = comp.firstString(2) ?? ""
                    let loc = comp.firstString(3) ?? ""
                    if loc.contains("CalculationEngine") || pref.contains("CalculationEngine") {
                        for tid in newTileRefsForCalcEngine {
                            var extRef = ProtoMessage()
                            extRef.setVarint(1, value: tid)
                            comp.appendData(6, data: extRef.encode())
                        }
                    }
                    updatedFields.append(ProtoField(number: 3, value: .bytes(comp.encode())))
                } else {
                    updatedFields.append(field)
                }
            }
            for comp in newTileComponents {
                updatedFields.append(ProtoField(number: 3, value: .bytes(comp.encode())))
            }
            metaProto.fields = updatedFields

            try replaceSegmentPayload(
                in: &fileSegments,
                file: metaFile,
                objectID: 2,
                newPayload: metaProto.encode(),
                newObjectReferences: nil
            )
            modifiedFiles.insert(metaFile)
        }

        for file in modifiedFiles {
            guard let segments = fileSegments[file], let idx = entryIndexByName[file] else { continue }
            var raw = Data()
            for seg in segments {
                raw.append(seg.encode())
            }
            let packed = IWAFraming.pack(raw)
            zipEntries[idx] = zipEntries[idx].replacingData(packed)
        }

        for item in newTileFiles {
            if let existingIdx = entryIndexByName[item.name] {
                zipEntries[existingIdx] = zipEntries[existingIdx].replacingData(item.data)
            } else {
                zipEntries.append(ZIPArchive.Entry(name: item.name, data: item.data))
            }
        }

        return try ZIPArchive.write(entries: zipEntries)
    }

    // MARK: - Document Decoding

    private static func decodeDocument(fromIWAFiles files: [String: Data]) throws -> NumbersDocumentData {
        var objects: [UInt64: (type: UInt32, payload: Data)] = [:]
        for (_, rawData) in files {
            let unpacked = try IWAFraming.unpack(rawData)
            let segments = try IWASegment.parseAll(from: unpacked)
            for seg in segments {
                if let first = seg.messages.first {
                    objects[seg.identifier] = (first.type, first.payload)
                }
            }
        }

        guard let docObj = objects[1] else {
            throw NumbersArchiveError.invalidArchive
        }
        let docProto = try ProtoMessage(data: docObj.payload)
        let sheetRefs = docProto.allMessages(1).compactMap { $0.firstVarint(1) }

        var tables: [NumbersTableData] = []
        for sheetID in sheetRefs {
            guard let sheetObj = objects[sheetID], sheetObj.type == 2 else { continue }
            let sheetProto = try ProtoMessage(data: sheetObj.payload)
            let sheetName = sheetProto.firstString(1) ?? ""
            let drawableRefs = sheetProto.allMessages(2).compactMap { $0.firstVarint(1) }

            for drawableID in drawableRefs {
                guard let drawableObj = objects[drawableID], drawableObj.type == 6000 else { continue }
                let tiProto = try ProtoMessage(data: drawableObj.payload)
                guard let tmID = tiProto.firstMessage(2)?.firstVarint(1),
                      let tmObj = objects[tmID],
                      tmObj.type == 6001 else { continue }
                let table = try decodeTable(sheetName: sheetName, tableModelPayload: tmObj.payload, objects: objects)
                tables.append(table)
            }
        }

        return NumbersDocumentData(tables: tables)
    }

    private static func decodeTable(
        sheetName: String,
        tableModelPayload: Data,
        objects: [UInt64: (type: UInt32, payload: Data)]
    ) throws -> NumbersTableData {
        let tmProto = try ProtoMessage(data: tableModelPayload)
        let tableName = tmProto.firstString(8) ?? sheetName
        let totalRows = Int(tmProto.firstVarint(6) ?? 0)
        let totalCols = Int(tmProto.firstVarint(7) ?? 0)

        guard let dataStore = tmProto.firstMessage(4) else {
            return NumbersTableData(sheetName: sheetName, tableName: tableName, rows: [])
        }

        var stringTable: [Int32: String] = [:]
        if let strTableID = dataStore.firstMessage(4)?.firstVarint(1),
           let strObj = objects[strTableID] {
            stringTable = try decodeDataListStrings(payload: strObj.payload, objects: objects)
        }

        var richTextTable: [Int32: String] = [:]
        if let richID = dataStore.firstMessage(17)?.firstVarint(1),
           let richObj = objects[richID] {
            richTextTable = try decodeDataListStrings(payload: richObj.payload, objects: objects)
        }

        var rows = Array(repeating: Array(repeating: NumbersCellValue.empty, count: totalCols), count: totalRows)

        if let tilesMsg = dataStore.firstMessage(3) {
            let tileSize = Int(tilesMsg.firstVarint(2) ?? 256)
            let effectiveTileSize = tileSize > 0 ? tileSize : 256
            var tileEntries: [(tileID: Int, objectID: UInt64)] = []
            for entry in tilesMsg.allMessages(1) {
                let tid = Int(entry.firstVarint(1) ?? 0)
                if let objID = entry.firstMessage(2)?.firstVarint(1) {
                    tileEntries.append((tileID: tid, objectID: objID))
                }
            }
            tileEntries.sort { $0.tileID < $1.tileID }

            for item in tileEntries {
                guard let tileObj = objects[item.objectID], tileObj.type == 6002 else { continue }
                let tileProto = try ProtoMessage(data: tileObj.payload)
                let baseRow = item.tileID * effectiveTileSize
                let rowInfos = tileProto.allMessages(5)
                for rowInfo in rowInfos {
                    let localRow = Int(rowInfo.firstVarint(1) ?? 0)
                    let globalRow = baseRow + localRow
                    guard globalRow >= 0 && globalRow < totalRows else { continue }

                    let buffer = rowInfo.firstData(6) ?? Data()
                    let offsetsData = rowInfo.firstData(7) ?? Data()
                    let hasWideOffsets = (rowInfo.firstVarint(8) ?? 0) != 0

                    if !buffer.isEmpty && !offsetsData.isEmpty {
                        let decoded = decodeRowV5(
                            buffer: buffer,
                            offsetsData: offsetsData,
                            hasWideOffsets: hasWideOffsets,
                            colCount: totalCols,
                            stringTable: stringTable,
                            richTextTable: richTextTable
                        )
                        rows[globalRow] = decoded
                    } else if let preBuf = rowInfo.firstData(3),
                              let preOff = rowInfo.firstData(4),
                              !preBuf.isEmpty && !preOff.isEmpty,
                              preBuf != Data("🤠".utf8) {
                        let decoded = decodeRowPreBNC(
                            buffer: preBuf,
                            offsetsData: preOff,
                            hasWideOffsets: hasWideOffsets,
                            colCount: totalCols,
                            stringTable: stringTable,
                            richTextTable: richTextTable
                        )
                        rows[globalRow] = decoded
                    }
                }
            }
        }

        return NumbersTableData(sheetName: sheetName, tableName: tableName, rows: rows)
    }

    private static func decodeDataListStrings(
        payload: Data,
        objects: [UInt64: (type: UInt32, payload: Data)]
    ) throws -> [Int32: String] {
        let listProto = try ProtoMessage(data: payload)
        var result: [Int32: String] = [:]
        for entry in listProto.allMessages(3) {
            guard let keyRaw = entry.firstVarint(1) else { continue }
            let key = Int32(truncatingIfNeeded: keyRaw)
            if let str = entry.firstString(3) {
                result[key] = str
            } else if let richRef = entry.firstMessage(9)?.firstVarint(1),
                      let richPayloadObj = objects[richRef] {
                let richPayload = try ProtoMessage(data: richPayloadObj.payload)
                if let storageRef = richPayload.firstMessage(1)?.firstVarint(1),
                   let storageObj = objects[storageRef] {
                    let storageProto = try ProtoMessage(data: storageObj.payload)
                    let texts = storageProto.allData(3).compactMap { String(data: $0, encoding: .utf8) }
                    if !texts.isEmpty {
                        result[key] = texts.joined(separator: "\n")
                    }
                }
            }
        }
        return result
    }

    // MARK: - Cell Decoding & Encoding

    private static func decodeRowV5(
        buffer: Data,
        offsetsData: Data,
        hasWideOffsets: Bool,
        colCount: Int,
        stringTable: [Int32: String],
        richTextTable: [Int32: String]
    ) -> [NumbersCellValue] {
        var row = Array(repeating: NumbersCellValue.empty, count: colCount)
        let offsetCount = offsetsData.count / 2
        let limit = min(colCount, offsetCount)
        let bufBytes = [UInt8](buffer)
        let offBytes = [UInt8](offsetsData)

        for col in 0..<limit {
            let rawOff = Int16(bitPattern: UInt16(offBytes[col * 2]) | (UInt16(offBytes[col * 2 + 1]) << 8))
            guard rawOff >= 0 else { continue }
            let pos = hasWideOffsets ? Int(rawOff) * 4 : Int(rawOff)
            guard pos + 12 <= bufBytes.count else { continue }

            let cellType = bufBytes[pos + 1]
            let flags = UInt32(bufBytes[pos + 8])
                | (UInt32(bufBytes[pos + 9]) << 8)
                | (UInt32(bufBytes[pos + 10]) << 16)
                | (UInt32(bufBytes[pos + 11]) << 24)

            var cursor = pos + 12
            var decimalVal: Decimal?
            var doubleVal: Double?
            var dateVal: Date?
            var stringKey: Int32?
            var richTextKey: Int32?

            if flags & 0x000001 != 0 {
                if cursor + 16 <= bufBytes.count {
                    decimalVal = decodeDecimal128(bufBytes[cursor..<(cursor + 16)])
                }
                cursor += 16
            }
            if flags & 0x000002 != 0 {
                if cursor + 8 <= bufBytes.count {
                    doubleVal = decodeFloat64LE(bufBytes[cursor..<(cursor + 8)])
                }
                cursor += 8
            }
            if flags & 0x000004 != 0 {
                if cursor + 8 <= bufBytes.count {
                    let secs = decodeFloat64LE(bufBytes[cursor..<(cursor + 8)])
                    dateVal = Date(timeIntervalSinceReferenceDate: secs)
                }
                cursor += 8
            }
            if flags & 0x000008 != 0 {
                if cursor + 4 <= bufBytes.count {
                    stringKey = decodeInt32LE(bufBytes[cursor..<(cursor + 4)])
                }
                cursor += 4
            }
            if flags & 0x000010 != 0 {
                if cursor + 4 <= bufBytes.count {
                    richTextKey = decodeInt32LE(bufBytes[cursor..<(cursor + 4)])
                }
                cursor += 4
            }

            switch cellType {
            case 2, 10:
                if let d = decimalVal {
                    row[col] = .number(d)
                } else if let dbl = doubleVal {
                    row[col] = .number(Decimal(dbl))
                }
            case 3:
                if let key = stringKey, let str = stringTable[key] {
                    row[col] = .string(str)
                }
            case 5:
                if let dt = dateVal {
                    row[col] = .date(dt)
                }
            case 6:
                if let dbl = doubleVal {
                    row[col] = .bool(dbl != 0)
                }
            case 9:
                if let key = richTextKey, let str = richTextTable[key] {
                    row[col] = .string(str)
                } else if let key = stringKey, let str = stringTable[key] {
                    row[col] = .string(str)
                }
            default:
                break
            }
        }

        return row
    }

    private static func decodeRowPreBNC(
        buffer: Data,
        offsetsData: Data,
        hasWideOffsets: Bool,
        colCount: Int,
        stringTable: [Int32: String],
        richTextTable: [Int32: String]
    ) -> [NumbersCellValue] {
        var row = Array(repeating: NumbersCellValue.empty, count: colCount)
        let offsetCount = offsetsData.count / 2
        let limit = min(colCount, offsetCount)
        let bufBytes = [UInt8](buffer)
        let offBytes = [UInt8](offsetsData)

        for col in 0..<limit {
            let rawOff = Int16(bitPattern: UInt16(offBytes[col * 2]) | (UInt16(offBytes[col * 2 + 1]) << 8))
            guard rawOff >= 0 else { continue }
            let pos = hasWideOffsets ? Int(rawOff) * 4 : Int(rawOff)
            guard pos + 8 <= bufBytes.count else { continue }

            let cellType = bufBytes[pos + 1]
            let flags = UInt32(bufBytes[pos + 4])
                | (UInt32(bufBytes[pos + 5]) << 8)
                | (UInt32(bufBytes[pos + 6]) << 16)
                | (UInt32(bufBytes[pos + 7]) << 24)

            var cursor = pos + 8
            if flags & 0x0001 != 0 { cursor += 4 }
            if flags & 0x0002 != 0 { cursor += 4 }
            if flags & 0x0004 != 0 { cursor += 4 }
            if flags & 0x0008 != 0 { cursor += 4 }
            if flags & 0x0010 != 0 { cursor += 4 }

            switch cellType {
            case 2, 10:
                if cursor + 8 <= bufBytes.count {
                    let dbl = decodeFloat64LE(bufBytes[cursor..<(cursor + 8)])
                    row[col] = .number(Decimal(dbl))
                }
            case 3:
                if cursor + 4 <= bufBytes.count {
                    let key = decodeInt32LE(bufBytes[cursor..<(cursor + 4)])
                    if let s = stringTable[key] {
                        row[col] = .string(s)
                    }
                }
            case 5:
                if cursor + 8 <= bufBytes.count {
                    let secs = decodeFloat64LE(bufBytes[cursor..<(cursor + 8)])
                    row[col] = .date(Date(timeIntervalSinceReferenceDate: secs))
                }
            case 6:
                if cursor + 8 <= bufBytes.count {
                    let dbl = decodeFloat64LE(bufBytes[cursor..<(cursor + 8)])
                    row[col] = .bool(dbl != 0)
                }
            case 9:
                if cursor + 4 <= bufBytes.count {
                    let key = decodeInt32LE(bufBytes[cursor..<(cursor + 4)])
                    if let s = richTextTable[key] ?? stringTable[key] {
                        row[col] = .string(s)
                    }
                }
            default:
                break
            }
        }
        return row
    }

    private static func encodeTile(
        rows: [[NumbersCellValue]],
        colCount: Int,
        stringKeys: [String: Int32]
    ) throws -> Data {
        var tileProto = ProtoMessage()
        tileProto.setVarint(1, value: UInt64(colCount))
        tileProto.setVarint(2, value: UInt64(rows.count))

        var nonEmptyTotal: UInt64 = 0
        var rowInfoMessages: [Data] = []

        for (localRowIdx, row) in rows.enumerated() {
            var buffer = Data()
            var offsetsData = Data(capacity: colCount * 2)
            var rowNonEmpty: UInt64 = 0

            for col in 0..<colCount {
                let cell = col < row.count ? row[col] : .empty
                if cell == .empty {
                    offsetsData.append(0xFF)
                    offsetsData.append(0xFF)
                    continue
                }

                rowNonEmpty += 1
                nonEmptyTotal += 1
                let offsetUnitsValue = buffer.count / 4
                guard offsetUnitsValue <= Int(Int16.max) else {
                    throw NumbersArchiveError.unsupportedTemplate
                }
                let offsetUnits = Int16(offsetUnitsValue)
                let offsetPattern = UInt16(bitPattern: offsetUnits)
                offsetsData.append(UInt8(offsetPattern & 0xFF))
                offsetsData.append(UInt8((offsetPattern >> 8) & 0xFF))

                switch cell {
                case .empty:
                    break
                case .string(let s):
                    let key = stringKeys[s] ?? 0
                    buffer.append(contentsOf: [5, 3, 0, 0, 0, 0, 0x80, 0x00, 0x08, 0x00, 0x00, 0x00])
                    appendInt32LE(key, to: &buffer)
                case .number(let d):
                    buffer.append(contentsOf: [5, 2, 0, 0, 0, 0, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00])
                    buffer.append(encodeDecimal128(d))
                case .date(let dt):
                    buffer.append(contentsOf: [5, 5, 0, 0, 0, 0, 0x00, 0x00, 0x04, 0x00, 0x00, 0x00])
                    appendFloat64LE(dt.timeIntervalSinceReferenceDate, to: &buffer)
                case .bool(let b):
                    buffer.append(contentsOf: [5, 6, 0, 0, 0, 0, 0x00, 0x00, 0x02, 0x00, 0x00, 0x00])
                    appendFloat64LE(b ? 1.0 : 0.0, to: &buffer)
                }
            }

            var rowInfo = ProtoMessage()
            rowInfo.setVarint(1, value: UInt64(localRowIdx))
            rowInfo.setVarint(2, value: rowNonEmpty)
            rowInfo.setData(3, data: Data("🤠".utf8))
            rowInfo.setData(4, data: Data("🤠".utf8))
            rowInfo.setVarint(5, value: 5)
            rowInfo.setData(6, data: buffer)
            rowInfo.setData(7, data: offsetsData)
            rowInfo.setVarint(8, value: 1)
            rowInfoMessages.append(rowInfo.encode())
        }

        tileProto.setVarint(3, value: nonEmptyTotal)
        tileProto.setVarint(4, value: UInt64(rows.count))
        for msg in rowInfoMessages {
            tileProto.appendData(5, data: msg)
        }
        tileProto.setVarint(6, value: 5)
        tileProto.setVarint(7, value: 1)
        tileProto.setVarint(8, value: 1)

        return tileProto.encode()
    }

    // MARK: - Binary Primitives & Decimal128

    private static func decodeInt32LE(_ slice: ArraySlice<UInt8>) -> Int32 {
        let base = slice.startIndex
        let bits = UInt32(slice[base])
            | (UInt32(slice[base + 1]) << 8)
            | (UInt32(slice[base + 2]) << 16)
            | (UInt32(slice[base + 3]) << 24)
        return Int32(bitPattern: bits)
    }

    private static func appendInt32LE(_ value: Int32, to data: inout Data) {
        let bits = UInt32(bitPattern: value)
        data.append(UInt8(bits & 0xFF))
        data.append(UInt8((bits >> 8) & 0xFF))
        data.append(UInt8((bits >> 16) & 0xFF))
        data.append(UInt8((bits >> 24) & 0xFF))
    }

    private static func decodeFloat64LE(_ slice: ArraySlice<UInt8>) -> Double {
        let base = slice.startIndex
        var bits: UInt64 = 0
        for idx in 0..<8 {
            bits |= UInt64(slice[base + idx]) << (idx * 8)
        }
        return Double(bitPattern: bits)
    }

    private static func appendFloat64LE(_ value: Double, to data: inout Data) {
        let bits = value.bitPattern
        for idx in 0..<8 {
            data.append(UInt8((bits >> (idx * 8)) & 0xFF))
        }
    }

    private static func decodeDecimal128(_ slice: ArraySlice<UInt8>) -> Decimal {
        let base = slice.startIndex
        let b15 = slice[base + 15]
        let b14 = slice[base + 14]
        let isNegative = (b15 & 0x80) != 0

        if (b15 & 0x60) == 0x60 {
            if (b15 & 0x78) == 0x78 {
                return 0
            }
            return 0
        }

        let biasedExp = (Int(b15 & 0x7F) << 7) | Int(b14 >> 1)
        let exp = biasedExp - 0x1820

        var lo: UInt64 = 0
        for i in 0..<8 {
            lo |= UInt64(slice[base + i]) << (i * 8)
        }
        var hi: UInt64 = 0
        for i in 8..<14 {
            hi |= UInt64(slice[base + i]) << ((i - 8) * 8)
        }
        hi |= UInt64(b14 & 0x01) << 48

        if hi == 0 && lo == 0 {
            return .zero
        }

        let significand: Decimal
        if hi == 0 {
            significand = Decimal(lo)
        } else {
            let two64 = Decimal(string: "18446744073709551616", locale: Locale(identifier: "en_US_POSIX")) ?? 0
            significand = Decimal(hi) * two64 + Decimal(lo)
        }

        let clampedExp = max(-128, min(127, exp))
        return Decimal(sign: isNegative ? .minus : .plus, exponent: clampedExp, significand: significand)
    }

    private static func encodeDecimal128(_ decimal: Decimal) -> Data {
        if decimal.isNaN {
            return Data(repeating: 0, count: 16)
        }
        if decimal.isZero {
            var bytes = [UInt8](repeating: 0, count: 16)
            let biasedExp = 0x1820
            bytes[14] = UInt8((biasedExp & 0x7F) << 1)
            bytes[15] = UInt8((biasedExp >> 7) & 0x7F)
            return Data(bytes)
        }

        let isNegative = decimal.isSignMinus
        var exp = decimal.exponent
        var digitString = (decimal.significand as NSDecimalNumber)
            .description(withLocale: Locale(identifier: "en_US_POSIX"))

        if digitString.count > 34 {
            let drop = digitString.count - 34
            digitString = String(digitString.prefix(34))
            exp += drop
        }

        var lo: UInt64 = 0
        var hi: UInt64 = 0
        for ch in digitString {
            guard let d = ch.wholeNumberValue else { continue }
            let (highPart, lowPart) = lo.multipliedFullWidth(by: 10)
            let (sumLo, c1) = lowPart.addingReportingOverflow(UInt64(d))
            lo = sumLo
            let carry = highPart + (c1 ? 1 : 0)
            hi = hi * 10 + carry
        }

        let biasedExp = max(0, min(0x3FFF, exp + 0x1820))
        var bytes = [UInt8](repeating: 0, count: 16)
        for i in 0..<8 {
            bytes[i] = UInt8((lo >> (i * 8)) & 0xFF)
        }
        for i in 8..<14 {
            bytes[i] = UInt8((hi >> ((i - 8) * 8)) & 0xFF)
        }
        bytes[14] = UInt8((hi >> 48) & 0x01) | UInt8((biasedExp & 0x7F) << 1)
        bytes[15] = UInt8((biasedExp >> 7) & 0x7F) | (isNegative ? 0x80 : 0x00)
        return Data(bytes)
    }

    // MARK: - Segment Mutation

    private static func replaceSegmentPayload(
        in fileSegments: inout [String: [IWASegment]],
        file: String,
        objectID: UInt64,
        newPayload: Data,
        newObjectReferences: [UInt64]?
    ) throws {
        guard var segments = fileSegments[file],
              let segIdx = segments.firstIndex(where: { $0.identifier == objectID }),
              !segments[segIdx].messages.isEmpty else {
            throw NumbersArchiveError.corruptedIWA
        }

        var segment = segments[segIdx]
        var msg = segment.messages[0]
        msg.payload = newPayload
        msg.info.setVarint(3, value: UInt64(newPayload.count))
        if let newObjectReferences {
            msg.info.setPackedVarints(5, values: newObjectReferences)
        }
        segment.messages[0] = msg

        var updatedArchFields: [ProtoField] = []
        var replacedMessageInfo = false
        for field in segment.archiveInfo.fields {
            if field.number == 2 && !replacedMessageInfo {
                updatedArchFields.append(ProtoField(number: 2, value: .bytes(msg.info.encode())))
                replacedMessageInfo = true
            } else {
                updatedArchFields.append(field)
            }
        }
        segment.archiveInfo.fields = updatedArchFields
        segments[segIdx] = segment
        fileSegments[file] = segments
    }
}

// MARK: - IWA Framing & Snappy

private enum IWAFraming {
    static func unpack(_ data: Data) throws -> Data {
        let bytes = [UInt8](data)
        guard !bytes.isEmpty else { return Data() }
        if bytes[0] != 0x00 {
            return data
        }

        var pos = 0
        var output = Data()
        while pos < bytes.count {
            if bytes[pos] != 0x00 {
                if pos == 0 { return data }
                throw NumbersArchiveError.corruptedIWA
            }
            guard pos + 4 <= bytes.count else {
                if pos == 0 { return data }
                throw NumbersArchiveError.corruptedIWA
            }
            let chunkLen = Int(bytes[pos + 1]) | (Int(bytes[pos + 2]) << 8) | (Int(bytes[pos + 3]) << 16)
            pos += 4
            guard pos + chunkLen <= bytes.count else {
                if pos == 4 { return data }
                throw NumbersArchiveError.corruptedIWA
            }
            do {
                let decompressed = try snappyDecompress(bytes[pos..<(pos + chunkLen)])
                output.append(contentsOf: decompressed)
            } catch {
                if pos == 4 { return data }
                throw error
            }
            pos += chunkLen
        }
        return output
    }

    static func pack(_ data: Data) -> Data {
        let bytes = [UInt8](data)
        let maxSlice = 65536
        var result = Data()
        if bytes.isEmpty {
            let compressed = snappyEncodeLiteralOnly(ArraySlice<UInt8>())
            let cLen = compressed.count
            result.append(0x00)
            result.append(UInt8(cLen & 0xFF))
            result.append(UInt8((cLen >> 8) & 0xFF))
            result.append(UInt8((cLen >> 16) & 0xFF))
            result.append(contentsOf: compressed)
            return result
        }

        var offset = 0
        while offset < bytes.count {
            let end = min(bytes.count, offset + maxSlice)
            let compressed = snappyEncodeLiteralOnly(bytes[offset..<end])
            let cLen = compressed.count
            result.append(0x00)
            result.append(UInt8(cLen & 0xFF))
            result.append(UInt8((cLen >> 8) & 0xFF))
            result.append(UInt8((cLen >> 16) & 0xFF))
            result.append(contentsOf: compressed)
            offset = end
        }
        return result
    }

    private static func snappyEncodeLiteralOnly(_ slice: ArraySlice<UInt8>) -> [UInt8] {
        var out: [UInt8] = []
        appendVarint(UInt64(slice.count), to: &out)
        let count = slice.count
        if count == 0 {
            return out
        }
        if count <= 60 {
            out.append(UInt8((count - 1) << 2))
        } else if count <= 256 {
            out.append(UInt8(60 << 2))
            out.append(UInt8(count - 1))
        } else {
            out.append(UInt8(61 << 2))
            let n = count - 1
            out.append(UInt8(n & 0xFF))
            out.append(UInt8((n >> 8) & 0xFF))
        }
        out.append(contentsOf: slice)
        return out
    }

    private static func snappyDecompress(_ slice: ArraySlice<UInt8>) throws -> [UInt8] {
        var i = slice.startIndex
        let end = slice.endIndex
        var uncompressedLen = 0
        var shift = 0
        while true {
            guard i < end else { throw NumbersArchiveError.corruptedIWA }
            let b = slice[i]
            i += 1
            uncompressedLen |= Int(b & 0x7F) << shift
            if (b & 0x80) == 0 { break }
            shift += 7
            if shift > 35 { throw NumbersArchiveError.corruptedIWA }
        }

        var out: [UInt8] = []
        out.reserveCapacity(uncompressedLen)

        while i < end {
            let tag = slice[i]
            i += 1
            let tagType = tag & 0x03
            switch tagType {
            case 0:
                let lenCode = Int(tag >> 2)
                let litLen: Int
                if lenCode < 60 {
                    litLen = lenCode + 1
                } else {
                    let numBytes = lenCode - 59
                    guard i + numBytes <= end else { throw NumbersArchiveError.corruptedIWA }
                    var lenVal = 0
                    for k in 0..<numBytes {
                        lenVal |= Int(slice[i + k]) << (k * 8)
                    }
                    i += numBytes
                    litLen = lenVal + 1
                }
                guard i + litLen <= end else { throw NumbersArchiveError.corruptedIWA }
                out.append(contentsOf: slice[i..<(i + litLen)])
                i += litLen
            case 1:
                guard i < end else { throw NumbersArchiveError.corruptedIWA }
                let copyLen = ((Int(tag) >> 2) & 0x07) + 4
                let offset = ((Int(tag) >> 5) << 8) | Int(slice[i])
                i += 1
                guard offset > 0 && offset <= out.count else { throw NumbersArchiveError.corruptedIWA }
                for _ in 0..<copyLen {
                    out.append(out[out.count - offset])
                }
            case 2:
                guard i + 2 <= end else { throw NumbersArchiveError.corruptedIWA }
                let copyLen = (Int(tag) >> 2) + 1
                let offset = Int(slice[i]) | (Int(slice[i + 1]) << 8)
                i += 2
                guard offset > 0 && offset <= out.count else { throw NumbersArchiveError.corruptedIWA }
                for _ in 0..<copyLen {
                    out.append(out[out.count - offset])
                }
            default:
                guard i + 4 <= end else { throw NumbersArchiveError.corruptedIWA }
                let copyLen = (Int(tag) >> 2) + 1
                let offset = Int(slice[i])
                    | (Int(slice[i + 1]) << 8)
                    | (Int(slice[i + 2]) << 16)
                    | (Int(slice[i + 3]) << 24)
                i += 4
                guard offset > 0 && offset <= out.count else { throw NumbersArchiveError.corruptedIWA }
                for _ in 0..<copyLen {
                    out.append(out[out.count - offset])
                }
            }
        }

        guard out.count == uncompressedLen else {
            throw NumbersArchiveError.corruptedIWA
        }
        return out
    }

    private static func appendVarint(_ value: UInt64, to out: inout [UInt8]) {
        var v = value
        while v >= 0x80 {
            out.append(UInt8(v & 0x7F) | 0x80)
            v >>= 7
        }
        out.append(UInt8(v))
    }
}

// MARK: - IWA Segment

private struct IWASegment {
    let identifier: UInt64
    var archiveInfo: ProtoMessage
    var messages: [(info: ProtoMessage, type: UInt32, payload: Data)]

    static func parseAll(from data: Data) throws -> [IWASegment] {
        let bytes = [UInt8](data)
        var pos = 0
        var result: [IWASegment] = []

        while pos < bytes.count {
            let (infoLen, nextPos) = try ProtoVarint.read(bytes, from: pos)
            pos = nextPos
            let len = Int(infoLen)
            guard pos + len <= bytes.count else { throw NumbersArchiveError.corruptedIWA }
            let archiveInfoData = Data(bytes[pos..<(pos + len)])
            pos += len

            let archiveInfo = try ProtoMessage(data: archiveInfoData)
            let identifier = archiveInfo.firstVarint(1) ?? 0
            let messageInfos = archiveInfo.allMessages(2)

            var parsedMessages: [(info: ProtoMessage, type: UInt32, payload: Data)] = []
            for mi in messageInfos {
                let mType = UInt32(truncatingIfNeeded: mi.firstVarint(1) ?? 0)
                let mLen = Int(mi.firstVarint(3) ?? 0)
                guard pos + mLen <= bytes.count else { throw NumbersArchiveError.corruptedIWA }
                let payload = Data(bytes[pos..<(pos + mLen)])
                pos += mLen
                parsedMessages.append((info: mi, type: mType, payload: payload))
            }

            result.append(IWASegment(identifier: identifier, archiveInfo: archiveInfo, messages: parsedMessages))
        }

        return result
    }

    func encode() -> Data {
        let infoData = archiveInfo.encode()
        var out = Data()
        ProtoVarint.write(UInt64(infoData.count), to: &out)
        out.append(infoData)
        for msg in messages {
            out.append(msg.payload)
        }
        return out
    }
}

// MARK: - Protobuf Wire Codec

private enum ProtoWireValue: Equatable {
    case varint(UInt64)
    case fixed64(Data)
    case bytes(Data)
    case fixed32(Data)
}

private struct ProtoField: Equatable {
    let number: Int
    let value: ProtoWireValue
}

private enum ProtoVarint {
    static func read(_ bytes: [UInt8], from index: Int) throws -> (UInt64, Int) {
        var i = index
        var value: UInt64 = 0
        var shift: UInt64 = 0
        while true {
            guard i < bytes.count else { throw NumbersArchiveError.corruptedIWA }
            let b = bytes[i]
            i += 1
            value |= UInt64(b & 0x7F) << shift
            if (b & 0x80) == 0 {
                return (value, i)
            }
            shift += 7
            if shift >= 70 { throw NumbersArchiveError.corruptedIWA }
        }
    }

    static func write(_ value: UInt64, to data: inout Data) {
        var v = value
        while v >= 0x80 {
            data.append(UInt8(v & 0x7F) | 0x80)
            v >>= 7
        }
        data.append(UInt8(v))
    }
}

private struct ProtoMessage {
    var fields: [ProtoField] = []

    init() {}

    init(data: Data) throws {
        let bytes = [UInt8](data)
        var pos = 0
        var parsed: [ProtoField] = []

        while pos < bytes.count {
            let (tag, nextPos) = try ProtoVarint.read(bytes, from: pos)
            pos = nextPos
            let fieldNumber = Int(tag >> 3)
            let wireType = UInt8(tag & 0x07)

            switch wireType {
            case 0:
                let (val, p) = try ProtoVarint.read(bytes, from: pos)
                pos = p
                parsed.append(ProtoField(number: fieldNumber, value: .varint(val)))
            case 1:
                guard pos + 8 <= bytes.count else { throw NumbersArchiveError.corruptedIWA }
                parsed.append(ProtoField(number: fieldNumber, value: .fixed64(Data(bytes[pos..<(pos + 8)]))))
                pos += 8
            case 2:
                let (len, p) = try ProtoVarint.read(bytes, from: pos)
                pos = p
                let intLen = Int(len)
                guard pos + intLen <= bytes.count else { throw NumbersArchiveError.corruptedIWA }
                parsed.append(ProtoField(number: fieldNumber, value: .bytes(Data(bytes[pos..<(pos + intLen)]))))
                pos += intLen
            case 5:
                guard pos + 4 <= bytes.count else { throw NumbersArchiveError.corruptedIWA }
                parsed.append(ProtoField(number: fieldNumber, value: .fixed32(Data(bytes[pos..<(pos + 4)]))))
                pos += 4
            default:
                throw NumbersArchiveError.corruptedIWA
            }
        }
        self.fields = parsed
    }

    func encode() -> Data {
        var out = Data()
        for field in fields {
            let wireType: UInt64
            switch field.value {
            case .varint: wireType = 0
            case .fixed64: wireType = 1
            case .bytes: wireType = 2
            case .fixed32: wireType = 5
            }
            let tag = (UInt64(field.number) << 3) | wireType
            ProtoVarint.write(tag, to: &out)
            switch field.value {
            case .varint(let v):
                ProtoVarint.write(v, to: &out)
            case .fixed64(let d), .bytes(let d):
                if wireType == 2 {
                    ProtoVarint.write(UInt64(d.count), to: &out)
                }
                out.append(d)
            case .fixed32(let d):
                out.append(d)
            }
        }
        return out
    }

    func firstVarint(_ number: Int) -> UInt64? {
        for f in fields where f.number == number {
            if case .varint(let v) = f.value { return v }
        }
        return nil
    }

    func firstData(_ number: Int) -> Data? {
        for f in fields where f.number == number {
            if case .bytes(let d) = f.value { return d }
        }
        return nil
    }

    func firstString(_ number: Int) -> String? {
        firstData(number).flatMap { String(data: $0, encoding: .utf8) }
    }

    func firstMessage(_ number: Int) -> ProtoMessage? {
        guard let d = firstData(number) else { return nil }
        return try? ProtoMessage(data: d)
    }

    func allData(_ number: Int) -> [Data] {
        fields.compactMap { f in
            guard f.number == number, case .bytes(let d) = f.value else { return nil }
            return d
        }
    }

    func allMessages(_ number: Int) -> [ProtoMessage] {
        allData(number).compactMap { try? ProtoMessage(data: $0) }
    }

    func packedVarints(_ number: Int) -> [UInt64] {
        var result: [UInt64] = []
        for f in fields where f.number == number {
            switch f.value {
            case .varint(let v):
                result.append(v)
            case .bytes(let d):
                let bytes = [UInt8](d)
                var pos = 0
                while pos < bytes.count {
                    if let (v, next) = try? ProtoVarint.read(bytes, from: pos) {
                        result.append(v)
                        pos = next
                    } else {
                        break
                    }
                }
            default:
                break
            }
        }
        return result
    }

    mutating func setVarint(_ number: Int, value: UInt64) {
        let replacement = ProtoField(number: number, value: .varint(value))
        if let idx = fields.firstIndex(where: { $0.number == number }) {
            fields[idx] = replacement
            var seenFirst = false
            fields.removeAll { field in
                guard field.number == number else { return false }
                if !seenFirst {
                    seenFirst = true
                    return false
                }
                return true
            }
        } else {
            fields.append(replacement)
        }
    }

    mutating func setData(_ number: Int, data: Data) {
        if let idx = fields.firstIndex(where: { $0.number == number }) {
            fields[idx] = ProtoField(number: number, value: .bytes(data))
        } else {
            fields.append(ProtoField(number: number, value: .bytes(data)))
        }
    }

    mutating func setString(_ number: Int, value: String) {
        setData(number, data: Data(value.utf8))
    }

    mutating func setFloat(_ number: Int, value: Float) {
        let bits = value.bitPattern
        let data = Data([
            UInt8(bits & 0xFF),
            UInt8((bits >> 8) & 0xFF),
            UInt8((bits >> 16) & 0xFF),
            UInt8((bits >> 24) & 0xFF),
        ])
        if let idx = fields.firstIndex(where: { $0.number == number }) {
            fields[idx] = ProtoField(number: number, value: .fixed32(data))
        } else {
            fields.append(ProtoField(number: number, value: .fixed32(data)))
        }
    }

    mutating func setPackedVarints(_ number: Int, values: [UInt64]) {
        var packed = Data()
        for v in values {
            ProtoVarint.write(v, to: &packed)
        }
        remove(number)
        if !packed.isEmpty {
            fields.append(ProtoField(number: number, value: .bytes(packed)))
        }
    }

    mutating func appendData(_ number: Int, data: Data) {
        fields.append(ProtoField(number: number, value: .bytes(data)))
    }

    mutating func remove(_ number: Int) {
        fields.removeAll { $0.number == number }
    }
}

// MARK: - ZIP Reader & Writer

private enum ZIPArchive {
    struct Entry {
        let name: String
        let data: Data
        let compressedData: Data
        let method: UInt16
        let crc32: UInt32
        let modTime: UInt16
        let modDate: UInt16
        let externalAttrs: UInt32

        init(name: String, data: Data) {
            self.name = name
            self.data = data
            self.crc32 = ZIPArchive.crc32(data)
            let compressed = ZIPArchive.deflate(data)
            if let compressed, compressed.count < data.count {
                self.compressedData = compressed
                self.method = 8
            } else {
                self.compressedData = data
                self.method = 0
            }
            self.modTime = 0
            self.modDate = 0x5421
            self.externalAttrs = 0
        }

        init(
            name: String,
            data: Data,
            compressedData: Data,
            method: UInt16,
            crc32: UInt32,
            modTime: UInt16,
            modDate: UInt16,
            externalAttrs: UInt32
        ) {
            self.name = name
            self.data = data
            self.compressedData = compressedData
            self.method = method
            self.crc32 = crc32
            self.modTime = modTime
            self.modDate = modDate
            self.externalAttrs = externalAttrs
        }

        func replacingData(_ newData: Data) -> Entry {
            Entry(name: name, data: newData)
        }
    }

    static func read(data: Data) throws -> [Entry] {
        let bytes = [UInt8](data)
        guard bytes.count >= 22 else { throw NumbersArchiveError.invalidArchive }

        let minOffset = max(0, bytes.count - 65557)
        var eocdOffset: Int?
        var scan = bytes.count - 22
        while scan >= minOffset {
            if bytes[scan] == 0x50 && bytes[scan + 1] == 0x4B && bytes[scan + 2] == 0x05 && bytes[scan + 3] == 0x06 {
                let commentLen = Int(readUInt16LE(bytes, at: scan + 20))
                if scan + 22 + commentLen == bytes.count {
                    eocdOffset = scan
                    break
                }
            }
            scan -= 1
        }
        guard let eocd = eocdOffset else { throw NumbersArchiveError.invalidArchive }

        let entryCount = Int(readUInt16LE(bytes, at: eocd + 10))
        let cdOffset = Int(readUInt32LE(bytes, at: eocd + 16))
        guard cdOffset <= eocd else { throw NumbersArchiveError.invalidArchive }

        var entries: [Entry] = []
        var cursor = cdOffset

        for _ in 0..<entryCount {
            guard cursor + 46 <= eocd,
                  bytes[cursor] == 0x50,
                  bytes[cursor + 1] == 0x4B,
                  bytes[cursor + 2] == 0x01,
                  bytes[cursor + 3] == 0x02 else {
                throw NumbersArchiveError.invalidArchive
            }

            let method = readUInt16LE(bytes, at: cursor + 10)
            let modTime = readUInt16LE(bytes, at: cursor + 12)
            let modDate = readUInt16LE(bytes, at: cursor + 14)
            let crc = readUInt32LE(bytes, at: cursor + 16)
            let compSize = Int(readUInt32LE(bytes, at: cursor + 20))
            let uncompSize = Int(readUInt32LE(bytes, at: cursor + 24))
            let nameLen = Int(readUInt16LE(bytes, at: cursor + 28))
            let extraLen = Int(readUInt16LE(bytes, at: cursor + 30))
            let commentLen = Int(readUInt16LE(bytes, at: cursor + 32))
            let extAttrs = readUInt32LE(bytes, at: cursor + 38)
            let localOffset = Int(readUInt32LE(bytes, at: cursor + 42))

            guard cursor + 46 + nameLen + extraLen + commentLen <= eocd else { throw NumbersArchiveError.invalidArchive }
            let name = String(bytes: bytes[(cursor + 46)..<(cursor + 46 + nameLen)], encoding: .utf8) ?? ""
            cursor += 46 + nameLen + extraLen + commentLen

            if name.hasSuffix("/") { continue }

            guard localOffset + 30 <= bytes.count,
                  bytes[localOffset] == 0x50,
                  bytes[localOffset + 1] == 0x4B,
                  bytes[localOffset + 2] == 0x03,
                  bytes[localOffset + 3] == 0x04 else {
                throw NumbersArchiveError.invalidArchive
            }

            let lNameLen = Int(readUInt16LE(bytes, at: localOffset + 26))
            let lExtraLen = Int(readUInt16LE(bytes, at: localOffset + 28))
            let dataStart = localOffset + 30 + lNameLen + lExtraLen
            guard dataStart + compSize <= bytes.count else { throw NumbersArchiveError.invalidArchive }

            let compSlice = Data(bytes[dataStart..<(dataStart + compSize)])
            let decoded: Data
            switch method {
            case 0:
                decoded = compSlice
            case 8:
                decoded = try inflate(compSlice, expectedSize: uncompSize)
            default:
                throw NumbersArchiveError.invalidArchive
            }
            guard crc32(decoded) == crc else { throw NumbersArchiveError.invalidArchive }

            entries.append(
                Entry(
                    name: name,
                    data: decoded,
                    compressedData: compSlice,
                    method: method,
                    crc32: crc,
                    modTime: modTime,
                    modDate: modDate,
                    externalAttrs: extAttrs
                )
            )
        }

        return entries
    }

    static func write(entries: [Entry]) throws -> Data {
        guard entries.count <= Int(UInt16.max) else {
            throw NumbersArchiveError.unsupportedTemplate
        }
        var out = Data()
        var centralDirectory = Data()

        for entry in entries {
            let nameData = Data(entry.name.utf8)
            guard nameData.count <= Int(UInt16.max),
                  out.count <= Int(UInt32.max),
                  entry.compressedData.count <= Int(UInt32.max),
                  entry.data.count <= Int(UInt32.max) else {
                throw NumbersArchiveError.unsupportedTemplate
            }
            let localOffset = UInt32(out.count)
            let compSize = UInt32(entry.compressedData.count)
            let uncompSize = UInt32(entry.data.count)

            appendUInt32LE(0x04034b50, to: &out)
            appendUInt16LE(20, to: &out)
            appendUInt16LE(0, to: &out)
            appendUInt16LE(entry.method, to: &out)
            appendUInt16LE(entry.modTime, to: &out)
            appendUInt16LE(entry.modDate, to: &out)
            appendUInt32LE(entry.crc32, to: &out)
            appendUInt32LE(compSize, to: &out)
            appendUInt32LE(uncompSize, to: &out)
            appendUInt16LE(UInt16(nameData.count), to: &out)
            appendUInt16LE(0, to: &out)
            out.append(nameData)
            out.append(entry.compressedData)

            appendUInt32LE(0x02014b50, to: &centralDirectory)
            appendUInt16LE(0x031E, to: &centralDirectory)
            appendUInt16LE(20, to: &centralDirectory)
            appendUInt16LE(0, to: &centralDirectory)
            appendUInt16LE(entry.method, to: &centralDirectory)
            appendUInt16LE(entry.modTime, to: &centralDirectory)
            appendUInt16LE(entry.modDate, to: &centralDirectory)
            appendUInt32LE(entry.crc32, to: &centralDirectory)
            appendUInt32LE(compSize, to: &centralDirectory)
            appendUInt32LE(uncompSize, to: &centralDirectory)
            appendUInt16LE(UInt16(nameData.count), to: &centralDirectory)
            appendUInt16LE(0, to: &centralDirectory)
            appendUInt16LE(0, to: &centralDirectory)
            appendUInt16LE(0, to: &centralDirectory)
            appendUInt16LE(0, to: &centralDirectory)
            appendUInt32LE(entry.externalAttrs, to: &centralDirectory)
            appendUInt32LE(localOffset, to: &centralDirectory)
            centralDirectory.append(nameData)
        }

        guard out.count <= Int(UInt32.max), centralDirectory.count <= Int(UInt32.max) else {
            throw NumbersArchiveError.unsupportedTemplate
        }
        let cdOffset = UInt32(out.count)
        let cdSize = UInt32(centralDirectory.count)
        out.append(centralDirectory)

        appendUInt32LE(0x06054b50, to: &out)
        appendUInt16LE(0, to: &out)
        appendUInt16LE(0, to: &out)
        appendUInt16LE(UInt16(entries.count), to: &out)
        appendUInt16LE(UInt16(entries.count), to: &out)
        appendUInt32LE(cdSize, to: &out)
        appendUInt32LE(cdOffset, to: &out)
        appendUInt16LE(0, to: &out)

        return out
    }

    private static func inflate(_ data: Data, expectedSize: Int) throws -> Data {
        if data.isEmpty { return Data() }
        var dstSize = expectedSize > 0 ? max(expectedSize + 16, 64) : max(data.count * 4, 4096)
        for _ in 0..<4 {
            var dst = [UInt8](repeating: 0, count: dstSize)
            let decoded = data.withUnsafeBytes { rawSrc -> Int in
                guard let base = rawSrc.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(&dst, dstSize, base, data.count, nil, COMPRESSION_ZLIB)
            }
            if decoded > 0 && decoded < dstSize {
                return Data(dst.prefix(decoded))
            }
            dstSize *= 2
        }
        throw NumbersArchiveError.invalidArchive
    }

    private static func deflate(_ data: Data) -> Data? {
        guard !data.isEmpty else { return nil }
        let dstSize = data.count + 512
        var dst = [UInt8](repeating: 0, count: dstSize)
        let encoded = data.withUnsafeBytes { rawSrc -> Int in
            guard let base = rawSrc.bindMemory(to: UInt8.self).baseAddress else { return 0 }
            return compression_encode_buffer(&dst, dstSize, base, data.count, nil, COMPRESSION_ZLIB)
        }
        guard encoded > 0 else { return nil }
        return Data(dst.prefix(encoded))
    }

    private static let crcTable: [UInt32] = (0..<256).map { i -> UInt32 in
        var c = UInt32(i)
        for _ in 0..<8 {
            c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1)
        }
        return c
    }

    private static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            let idx = Int((crc ^ UInt32(byte)) & 0xFF)
            crc = crcTable[idx] ^ (crc >> 8)
        }
        return crc ^ 0xFFFFFFFF
    }

    private static func readUInt16LE(_ bytes: [UInt8], at index: Int) -> UInt16 {
        UInt16(bytes[index]) | (UInt16(bytes[index + 1]) << 8)
    }

    private static func readUInt32LE(_ bytes: [UInt8], at index: Int) -> UInt32 {
        UInt32(bytes[index])
            | (UInt32(bytes[index + 1]) << 8)
            | (UInt32(bytes[index + 2]) << 16)
            | (UInt32(bytes[index + 3]) << 24)
    }

    private static func appendUInt16LE(_ value: UInt16, to data: inout Data) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
    }

    private static func appendUInt32LE(_ value: UInt32, to data: inout Data) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8((value >> 16) & 0xFF))
        data.append(UInt8((value >> 24) & 0xFF))
    }
}

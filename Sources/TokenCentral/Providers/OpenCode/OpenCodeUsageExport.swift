import Foundation

/// OpenCode Console's daily usage export. Rows are workspace usage by UTC day, member, provider, and model.
enum OpenCodeUsageExport {
    private static let measuredFields: [(measure: UsageMeasure, field: String)] = [
        (.requests, "requests"), (.inputTokens, "input_tokens"), (.outputTokens, "output_tokens"),
        (.cacheReadTokens, "cache_read_tokens"), (.spend, "cost_usd")
    ]
    private static let cacheWriteFields = ["cache_write_5m_tokens", "cache_write_1h_tokens"]

    /// A UTC day with no export rows. Zeroes are reported values here, so quiet ranges render as zero.
    static let quietDay = UsageDay(
        totals: .zero([.spend, .requests, .tokens, .inputTokens, .cacheReadTokens, .cacheWriteTokens, .outputTokens]),
        byModel: [:]
    )

    /// Rows summed per UTC day and per model, or nil when any row is malformed. Later columns are tolerated.
    static func days(_ body: Data) -> [Date: UsageDay]? {
        guard let text = String(data: body, encoding: .utf8), let rows = csvRows(text), let header = rows.first else { return nil }
        var fields: [String: Int] = [:]
        for (index, name) in header.enumerated() { fields[name] = index }
        let required = ["day", "model"] + measuredFields.map(\.field) + cacheWriteFields
        guard required.allSatisfy({ fields[$0] != nil }) else { return nil }

        var days: [Date: UsageDay] = [:]
        for row in rows.dropFirst() where row.contains(where: { !$0.isEmpty }) {
            guard row.count == header.count,
                  let datePart = value("day", in: row, fields: fields)?.wholeMatch(of: #/\d{4}-\d{2}-\d{2}/#)?.output,
                  let date = TokenCentralISO8601.date(from: "\(datePart)T00:00:00Z"),
                  let model = value("model", in: row, fields: fields)?.trimmed.nilIfEmpty,
                  var totals = totals(in: row, fields: fields)
            else { return nil }
            let input = totals[.inputTokens] ?? 0
            let output = totals[.outputTokens] ?? 0
            let cacheRead = totals[.cacheReadTokens] ?? 0
            let cacheWrite = totals[.cacheWriteTokens] ?? 0
            totals.values[.tokens] = input + output + cacheRead + cacheWrite
            days[date, default: quietDay].add(UsageDay(totals: totals, byModel: [model: totals]))
        }
        return days
    }

    private static func totals(in row: [String], fields: [String: Int]) -> UsageTotals? {
        var totals = UsageTotals()
        for (measure, field) in measuredFields {
            guard let raw = value(field, in: row, fields: fields), let number = ProviderParse.number(raw), number >= 0 else { return nil }
            totals.values[measure] = number
        }
        var cacheWrite = 0.0
        for field in cacheWriteFields {
            guard let raw = value(field, in: row, fields: fields), let number = ProviderParse.number(raw), number >= 0 else { return nil }
            cacheWrite += number
        }
        totals.values[.cacheWriteTokens] = cacheWrite
        return totals
    }

    private static func value(_ field: String, in row: [String], fields: [String: Int]) -> String? {
        fields[field].flatMap { row.indices.contains($0) ? row[$0] : nil }
    }

    /// A small RFC 4180 reader: quoted cells can hold commas and newlines, and `""` is one quote.
    private static func csvRows(_ text: String) -> [[String]]? {
        let characters = Array(text)
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        var index = 0

        func endRow() {
            row.append(field)
            field = ""
            rows.append(row)
            row = []
        }

        while index < characters.count {
            let character = characters[index]
            if quoted {
                if character == "\"" {
                    if index + 1 < characters.count, characters[index + 1] == "\"" {
                        field.append("\"")
                        index += 1
                    } else {
                        quoted = false
                    }
                } else {
                    field.append(character)
                }
            } else if character == "\"" {
                quoted = true
            } else if character == "," {
                row.append(field)
                field = ""
            } else if character == "\r\n" || character == "\r" || character == "\n" {
                // Character iteration combines CRLF into one grapheme, so all three spellings end a row.
                endRow()
            } else {
                field.append(character)
            }
            index += 1
        }
        guard !quoted else { return nil }
        if !field.isEmpty || !row.isEmpty { endRow() }
        return rows
    }
}

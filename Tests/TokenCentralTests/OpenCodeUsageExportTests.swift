import XCTest
@testable import TokenCentral

final class OpenCodeUsageExportTests: XCTestCase {
    private func day(_ text: String) throws -> Date {
        try XCTUnwrap(TokenCentralISO8601.date(from: "\(text)T00:00:00Z"))
    }

    func testTheExportAddsRowsByUTCDayAndModel() throws {
        let csv = """
        day,user_type,user_id,user_name,provider,model,requests,input_tokens,output_tokens,cache_read_tokens,cache_write_5m_tokens,cache_write_1h_tokens,cost_micro_cents,cost_usd
        2026-11-24,service_account,svcacct_1,"CI Pipeline, West",opencode-go,muse-spark,2,100,20,30,4,6,125000000,1.25
        2026-11-24,member,user_1,ada@example.com,opencode-go,muse-spark,1,50,10,20,2,3,25000000,0.25
        2026-11-24,member,user_1,ada@example.com,opencode-go,deepseek-flash,2,150,30,40,4,2,50000000,0.50
        2026-11-23,member,user_1,ada@example.com,opencode-go,muse-spark,4,200,40,60,8,12,300000000,3.00

        """
        let days = try XCTUnwrap(OpenCodeUsageExport.days(Data(csv.utf8)))

        let today = try XCTUnwrap(days[day("2026-11-24")])
        XCTAssertEqual(today.totals[.spend], 2)
        XCTAssertEqual(today.totals[.requests], 5)
        XCTAssertEqual(today.totals[.inputTokens], 300)
        XCTAssertEqual(today.totals[.cacheReadTokens], 90)
        XCTAssertEqual(today.totals[.cacheWriteTokens], 21)
        XCTAssertEqual(today.totals[.outputTokens], 60)
        XCTAssertEqual(today.totals[.tokens], 471)

        let muse = try XCTUnwrap(today.byModel?["muse-spark"])
        XCTAssertEqual(muse[.spend], 1.5)
        XCTAssertEqual(muse[.requests], 3)
        XCTAssertEqual(muse[.tokens], 245)
        let deepseek = try XCTUnwrap(today.byModel?["deepseek-flash"])
        XCTAssertEqual(deepseek[.spend], 0.5)
        XCTAssertEqual(deepseek[.tokens], 226)

        let yesterday = try XCTUnwrap(days[day("2026-11-23")])
        XCTAssertEqual(yesterday.totals[.spend], 3)
        XCTAssertEqual(yesterday.totals[.tokens], 320)
    }

    func testAHeaderOnlyExportIsAValidEmptyReport() throws {
        let csv = "day,user_type,user_id,user_name,provider,model,requests,input_tokens,output_tokens,cache_read_tokens,cache_write_5m_tokens,cache_write_1h_tokens,cost_micro_cents,cost_usd\r\n"
        XCTAssertEqual(OpenCodeUsageExport.days(Data(csv.utf8)), [:])
    }

    func testAMalformedRowRejectsTheWholeExport() throws {
        let malformed = [
            "day,model,requests,input_tokens,output_tokens,cache_read_tokens,cache_write_5m_tokens,cache_write_1h_tokens,cost_usd\n2026-11-24,muse,not-a-number,1,1,0,0,0,0.00\n",
            "day,user_type,user_id,user_name,provider,model,requests,input_tokens,output_tokens,cache_read_tokens,cache_write_5m_tokens,cache_write_1h_tokens,cost_micro_cents,cost_usd\nnot-a-date,member,user,name,opencode-go,muse,1,1,1,0,0,0,0,0.00\n",
            "day,user_type,user_id,user_name,provider,model,requests,input_tokens,output_tokens,cache_read_tokens,cache_write_5m_tokens,cache_write_1h_tokens,cost_micro_cents,cost_usd\n2026-11-24,member,user,name,opencode-go,muse,1,1,1,0,0,0,0,not-money\n"
        ]
        for csv in malformed {
            XCTAssertNil(OpenCodeUsageExport.days(Data(csv.utf8)), csv)
        }
    }
}

@testable import AIPlansBarCore
import Foundation
import Testing

struct ResetCreditsTests {
    @Test func claudeCedarEmberParsesAvailableAndFiltersPausedOrExpired() throws {
        let json = """
        {
          "five_hour": { "utilization": 40.0, "resets_at": "2026-12-06T20:00:00Z" },
          "seven_day": { "utilization": 92.0, "resets_at": "2026-12-12T20:00:00Z" },
          "cedar_ember": {
            "eligible": true,
            "grants": [
              {
                "resets_left": 1,
                "resets_total": 1,
                "starts_at": "2026-11-01T00:00:00Z",
                "ends_at": "2026-11-30T00:00:00Z",
                "paused": false
              },
              {
                "resets_left": 1,
                "resets_total": 1,
                "starts_at": "2026-12-01T00:00:00Z",
                "ends_at": "2026-12-25T00:00:00Z",
                "paused": true
              },
              {
                "resets_left": 2,
                "resets_total": 2,
                "starts_at": "2026-12-01T00:00:00Z",
                "ends_at": "2026-12-20T12:00:00Z",
                "paused": false
              },
              {
                "resets_left": 1,
                "resets_total": 1,
                "starts_at": null,
                "ends_at": null,
                "paused": false
              },
              {
                "resets_left": 1,
                "resets_total": 1,
                "starts_at": "2026-12-01T00:00:00Z",
                "ends_at": "2026-12-10T08:00:00Z",
                "paused": false
              },
              {
                "resets_left": -1,
                "paused": false
              }
            ]
          }
        }
        """

        let response = try ClaudeOAuthUsageFetcher._decodeUsageResponseForTesting(Data(json.utf8))
        let now = try #require(ClaudeOAuthUsageFetcher.parseISO8601Date("2026-12-06T15:00:00Z"))
        let snapshot = try #require(response.resetStatus?.snapshot(updatedAt: now))
        let available = snapshot.availableExpirations(at: now)

        // 1 (Dec 10) + 2 (Dec 20) + 1 (nil) = 4 available; expired, paused, and malformed excluded.
        #expect(available.count == 4)
        #expect(available[0] == ClaudeOAuthUsageFetcher.parseISO8601Date("2026-12-10T08:00:00Z"))
        #expect(available[1] == ClaudeOAuthUsageFetcher.parseISO8601Date("2026-12-20T12:00:00Z"))
        #expect(available[2] == ClaudeOAuthUsageFetcher.parseISO8601Date("2026-12-20T12:00:00Z"))
        #expect(available[3] == nil)
    }

    @Test func claudeCedarEmberIneligibleReturnsNil() throws {
        let json = """
        {
          "five_hour": { "utilization": 10.0 },
          "cedar_ember": {
            "eligible": false,
            "grants": [
              { "resets_left": 1, "resets_total": 1, "paused": false }
            ]
          }
        }
        """

        let response = try ClaudeOAuthUsageFetcher._decodeUsageResponseForTesting(Data(json.utf8))
        #expect(response.resetStatus?.snapshot(updatedAt: Date()) == nil)
    }

    @Test func codexResetCreditsParsesMicrosecondsAndFiltersExpiredAndOtherStatuses() throws {
        let json = """
        {
          "credits": [
            {
              "id": "RateLimitResetCredit_expired",
              "status": "available",
              "expires_at": "2026-06-17T00:39:53Z"
            },
            {
              "id": "RateLimitResetCredit_later",
              "status": "available",
              "expires_at": "2026-07-18T00:39:53.731630Z"
            },
            {
              "id": "RateLimitResetCredit_earlier",
              "status": "available",
              "expires_at": "2026-07-12T04:03:43.263391Z"
            },
            {
              "id": "RateLimitResetCredit_redeemed",
              "status": "redeemed",
              "expires_at": "2026-07-10T04:03:43Z"
            },
            {
              "id": "RateLimitResetCredit_bad_date",
              "status": "available",
              "expires_at": "not-a-date"
            }
          ],
          "available_count": 2
        }
        """

        let now = try #require(ClaudeOAuthUsageFetcher.parseISO8601Date("2026-07-01T00:00:00Z"))
        let decoded = try CodexOAuthUsageFetcher.decodeRateLimitResetCredits(Data(json.utf8), now: now)
        let snapshot = try #require(decoded)
        let available = snapshot.availableExpirations(at: now)

        #expect(available.count == 2)
        let first = try #require(available[0])
        let second = try #require(available[1])
        #expect(first < second)
    }

    @Test func codexResetCreditsRejectsNegativeCount() {
        let json = #"{"credits":[],"available_count":-1}"#
        #expect(throws: CodexOAuthFetchError.self) {
            _ = try CodexOAuthUsageFetcher.decodeRateLimitResetCredits(Data(json.utf8))
        }
    }

    @Test func codexResetCreditsFallsBackToAvailableCountWhenCreditsEmpty() throws {
        let json = #"{"credits":[],"available_count":2}"#
        let decoded = try CodexOAuthUsageFetcher.decodeRateLimitResetCredits(Data(json.utf8))
        let snapshot = try #require(decoded)
        #expect(snapshot.availableCount() == 2)
        #expect(snapshot.expirations == [nil, nil])
    }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:product_scanner_app/services/insights_service.dart';

void main() {
  group('InsightsService.weekStart', () {
    test('returns the Monday of the week', () {
      // Wednesday 9 Dec 2026 → Monday 7 Dec.
      expect(InsightsService.weekStart(DateTime(2026, 12, 9, 15, 30)), DateTime(2026, 12, 7));
      // Monday stays Monday, Sunday goes back six days.
      expect(InsightsService.weekStart(DateTime(2026, 12, 7)), DateTime(2026, 12, 7));
      expect(InsightsService.weekStart(DateTime(2026, 12, 13, 23, 59)), DateTime(2026, 12, 7));
      // Across a month / year boundary.
      expect(InsightsService.weekStart(DateTime(2027, 1, 1)), DateTime(2026, 12, 28));
    });
  });

  group('InsightsService.weeksToSend', () {
    final now = DateTime(2026, 12, 9, 10); // Wednesday; current week starts 7 Dec.

    test('nothing to send during the week consent was given', () {
      expect(InsightsService.weeksToSend(now: now, consentAt: DateTime(2026, 12, 8)), isEmpty);
    });

    test('sends finished weeks from the consent week, oldest first', () {
      final weeks = InsightsService.weeksToSend(now: now, consentAt: DateTime(2026, 11, 18));
      expect(weeks, [DateTime(2026, 11, 16), DateTime(2026, 11, 23), DateTime(2026, 11, 30)]);
    });

    test('resumes after the last week sent', () {
      final weeks = InsightsService.weeksToSend(
        now: now,
        consentAt: DateTime(2026, 11, 18),
        lastSent: DateTime(2026, 11, 23),
      );
      expect(weeks, [DateTime(2026, 11, 30)]);
      expect(
        InsightsService.weeksToSend(now: now, consentAt: DateTime(2026, 11, 18), lastSent: DateTime(2026, 11, 30)),
        isEmpty,
      );
    });

    test('never goes back more than maxWeeksBack weeks', () {
      final weeks = InsightsService.weeksToSend(now: now, consentAt: DateTime(2026, 1, 1));
      expect(weeks.length, InsightsService.maxWeeksBack);
      expect(weeks.first, DateTime(2026, 10, 12));
      expect(weeks.last, DateTime(2026, 11, 30));
      expect(weeks.every((w) => w.weekday == DateTime.monday), isTrue);
    });
  });
}

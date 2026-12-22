import 'package:flutter_test/flutter_test.dart';
import 'package:helloequb/screens/my_equb_screen.dart';
import 'package:helloequb/utils/my_equbs_visibility.dart';

void main() {
  final now = DateTime(2026, 12, 21, 15);

  test('unpaid equbs stay even when completed or past the end date', () {
    expect(
      keepEqubOnMyEqubs(
        status: 'completed',
        state: 'active',
        fullyPaid: false,
        endDate: DateTime(2026, 12, 1),
        now: now,
      ),
      isTrue,
    );
    expect(
      keepEqubOnMyEqubs(
        status: 'started',
        state: 'active',
        fullyPaid: false,
        endDate: DateTime(2026, 12, 1),
        now: now,
      ),
      isTrue,
    );
  });

  test('fully paid completed equbs leave My Equbs', () {
    expect(
      keepEqubOnMyEqubs(
        status: 'completed',
        state: 'active',
        fullyPaid: true,
        endDate: DateTime(2026, 12, 21),
        now: now,
      ),
      isFalse,
    );
  });

  test('fully paid open equbs leave only after the end date is 2+ days past', () {
    expect(
      keepEqubOnMyEqubs(
        status: 'started',
        state: 'active',
        fullyPaid: true,
        endDate: DateTime(2026, 12, 21),
        now: now,
      ),
      isTrue,
    );
    expect(
      keepEqubOnMyEqubs(
        status: 'started',
        state: 'active',
        fullyPaid: true,
        endDate: DateTime(2026, 12, 20),
        now: now,
      ),
      isTrue,
    );
    expect(
      keepEqubOnMyEqubs(
        status: 'started',
        state: 'active',
        fullyPaid: true,
        endDate: DateTime(2026, 12, 19),
        now: now,
      ),
      isFalse,
    );
  });

  test('fully paid open equbs stay when the end date is unknown', () {
    expect(
      keepEqubOnMyEqubs(
        status: 'started',
        state: 'active',
        fullyPaid: true,
        now: now,
      ),
      isTrue,
    );
  });

  test('PendingEqub hides a fully paid open equb 2 days after end date', () {
    final equb = PendingEqub(
      id: '1',
      name: 'Test',
      description: '',
      equbTypeId: 't',
      nextRoundLotteryType: 'finance',
      equbCategoryId: 'c',
      numberOfEqubers: 5,
      equbAmount: 100,
      status: 'started',
      staffId: 's',
      currentRound: 5,
      nextRound: 5,
      groupLimit: 1,
      serviceCharge: 0,
      startDate: DateTime(2026, 1, 1),
      endDate: DateTime(2026, 1, 5),
      state: 'active',
      branchId: 'b',
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
      lastPaidRound: 5,
    );

    expect(equb.isFullyPaid, isTrue);
    expect(equb.keepOnMyEqubs, isFalse);
  });
}

import 'package:helloequb/utils/equb_date_utils.dart';

/// My Equbs visibility.
///
/// Unpaid members always stay, including after the dashboard marks the equb
/// completed. Fully paid members leave when the equb is completed, or when the
/// equb is still open and its end date is at least 2 calendar days in the past.
bool keepEqubOnMyEqubs({
  required String status,
  required String state,
  required bool fullyPaid,
  DateTime? endDate,
  DateTime? now,
}) {
  if (state.trim().toLowerCase() == 'deleted') return false;
  if (!fullyPaid) return true;

  final completed = status.trim().toLowerCase() == 'completed';
  if (completed) return false;

  return !endDatePassedByAtLeastDays(endDate, days: 2, now: now);
}

/// True when [now]'s local calendar day is at least [days] after [endDate].
bool endDatePassedByAtLeastDays(
  DateTime? endDate, {
  required int days,
  DateTime? now,
}) {
  if (endDate == null) return false;

  final localEnd = endDate.toLocal();
  final localNow = (now ?? DateTime.now()).toLocal();
  final endDay = DateTime(localEnd.year, localEnd.month, localEnd.day);
  final today = DateTime(localNow.year, localNow.month, localNow.day);
  return today.difference(endDay).inDays >= days;
}

DateTime? resolveMyEqubsEndDate({
  DateTime? endDate,
  DateTime? startDate,
  required int numberOfRounds,
  int? intervalDays,
  String? typeName,
}) {
  if (endDate != null) return endDate;
  if (startDate == null) return null;
  return calculateEqubEndDate(
    startDate: startDate,
    numberOfRounds: numberOfRounds,
    intervalDays: intervalDays,
    typeName: typeName,
  );
}
